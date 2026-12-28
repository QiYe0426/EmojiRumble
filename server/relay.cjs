'use strict';

const { randomInt } = require('node:crypto');
const { readFileSync } = require('node:fs');
const http = require('node:http');
const https = require('node:https');
const { isIP } = require('node:net');
const { WebSocket, WebSocketServer } = require('ws');

const HOST_OPS = new Set([2, 3, 4, 5, 7]); // welcome, roster, begin, state, cue
const GUEST_OPS = new Set([1, 6]); // hello, input
const STATE = 5;
const MAX_FRAME = 1200;
const MAX_PLAYERS = 6;
const CONTROL_BYTES = 256;

// Monotonic token buckets allow short bursts without resetting on a clock boundary.
function bucket(capacity, perSecond) {
  let available = capacity;
  let last = performance.now();
  return (cost = 1) => {
    const now = performance.now();
    available = Math.min(capacity, available + (now - last) * perSecond / 1000);
    last = now;
    if (cost > available) return false;
    available -= cost;
    return true;
  };
}

function clientAddress(req, trustProxy) {
  const address = req.socket.remoteAddress || '';
  // Only an explicitly trusted local reverse proxy may set this header.
  if (trustProxy && ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(address)) {
    const ip = req.headers['x-real-ip'];
    if (typeof ip === 'string' && isIP(ip)) return ip;
  }
  return address;
}

function health(req, res) {
  const ok = req.method === 'GET' && req.url === '/health';
  res.writeHead(ok ? 200 : 404, {
    'Content-Type': 'text/plain; charset=utf-8',
    'Cache-Control': 'no-store'
  });
  res.end(ok ? 'OK\n' : '');
}

function createRelay({
  cert, key, trustProxy = false, handshakeMs = 5000, pingMs = 15000,
  maxClients = 2048, maxRooms = 768, maxPerIP = 48,
  dropStateAt = 32 * 1024, disconnectAt = 256 * 1024
} = {}) {
  if (Boolean(cert) !== Boolean(key)) throw new Error('TLS_CERT and TLS_KEY must be paired');
  const server = cert
    ? https.createServer({ cert: readFileSync(cert), key: readFileSync(key) }, health)
    : http.createServer(health);
  server.headersTimeout = 10000;
  server.requestTimeout = 15000;
  server.maxConnections = maxClients + 128;
  const wss = new WebSocketServer({
    noServer: true, perMessageDeflate: false, closeTimeout: 1500,
    // Leave enough headroom to return "invalid" for slightly oversized frames.
    maxPayload: 4096, maxFragments: 64, maxBufferedChunks: 256
  });
  const rooms = new Map();
  const sources = new Map();
  const peers = new Set();
  let stopping = false;

  function sourceFor(ip) {
    let source = sources.get(ip);
    if (!source && sources.size < 8192) {
      source = {
        open: 0, connect: bucket(60, 2), create: bucket(10, 0.2),
        join: bucket(20, 0.4), last: 0
      };
      sources.set(ip, source);
    }
    if (source) source.last = performance.now();
    return source;
  }

  function remove(peer) {
    if (!peers.delete(peer)) return;
    clearTimeout(peer.deadline);
    const room = peer.room;
    if (!room) return;
    room.members.delete(peer.id);
    if (peer.id === 1) {
      rooms.delete(room.code);
      for (const guest of room.members.values()) fail(guest, 'closed');
    } else {
      const host = room.members.get(1);
      if (host) deliver(host, JSON.stringify({ op: 'left', id: peer.id }));
    }
  }

  function fail(peer, reason) {
    remove(peer);
    const ws = peer.ws;
    if (ws.readyState !== WebSocket.OPEN) return;
    if (ws.bufferedAmount >= disconnectAt) return ws.terminate();
    ws.send(JSON.stringify({ op: 'error', reason }));
    ws.close(1008, reason);
  }

  function deliver(peer, message, state = false) {
    const ws = peer.ws;
    if (ws.readyState !== WebSocket.OPEN) return;
    if (ws.bufferedAmount >= disconnectAt) {
      remove(peer);
      ws.terminate();
      return;
    }
    if (state && ws.bufferedAmount >= dropStateAt) return;
    ws.send(message);
  }

  function enter(peer, bytes) {
    if (bytes.length > CONTROL_BYTES) return fail(peer, 'invalid');
    let req;
    try {
      req = JSON.parse(bytes.toString('utf8'));
    } catch {
      return fail(peer, 'invalid');
    }
    if (!req || !Number.isSafeInteger(req.v) || req.v < 1) return fail(peer, 'invalid');
    let room;
    let id = 1;
    if (req.op === 'create') {
      if (!peer.source.create()) return fail(peer, 'rate');
      if (rooms.size >= maxRooms) return fail(peer, 'busy');
      let code;
      do {
        code = String(randomInt(100000, 1000000));
      } while (rooms.has(code));
      room = { code, version: req.v, members: new Map() };
      rooms.set(code, room);
    } else if (req.op === 'join') {
      if (typeof req.code !== 'string' || !/^[0-9]{6}$/.test(req.code)) return fail(peer, 'invalid');
      if (!peer.source.join()) return fail(peer, 'rate');
      room = rooms.get(req.code);
      if (!room) return fail(peer, 'missing');
      if (req.v !== room.version) return fail(peer, 'version');
      if (room.members.size >= MAX_PLAYERS) return fail(peer, 'full');
      while (room.members.has(id)) id++;
    } else {
      return fail(peer, 'invalid');
    }
    clearTimeout(peer.deadline);
    peer.room = room;
    peer.id = id;
    // Hosts send frequent state snapshots and can produce many cues in one tick.
    peer.frames = id === 1 ? bucket(1600, 800) : bucket(300, 150);
    peer.bytes = id === 1 ? bucket(1024 * 1024, 512 * 1024) : bucket(64 * 1024, 32 * 1024);
    room.members.set(id, peer);
    deliver(peer, JSON.stringify({ op: 'ready', code: room.code, id }));
  }

  function route(peer, frame) {
    if (frame.length < 2 || frame.length > MAX_FRAME) return fail(peer, 'invalid');
    if (!peer.frames() || !peer.bytes(frame.length)) return fail(peer, 'rate');
    const target = frame[0];
    const op = frame[1];
    if (peer.id === 1) {
      if (target === 1 || target > MAX_PLAYERS || !HOST_OPS.has(op)) return fail(peer, 'invalid');
    } else if (target !== 1 || !GUEST_OPS.has(op)) {
      return fail(peer, 'invalid');
    }
    frame[0] = peer.id;
    const members = peer.room.members;
    if (target === 0) {
      for (const [id, recipient] of members) {
        if (id !== 1) deliver(recipient, frame, op === STATE);
      }
    } else {
      // The target may have left while this frame was in flight.
      const recipient = members.get(target);
      if (recipient) deliver(recipient, frame, op === STATE);
    }
  }

  function connected(ws, source) {
    const peer = { ws, source, alive: true };
    ws.on('error', () => { remove(peer); ws.terminate(); });
    ws.once('close', () => {
      remove(peer);
      if (source) source.open--;
    });
    if (source) source.open++;
    if (!source || stopping || wss.clients.size > maxClients) return fail(peer, 'busy');
    if (source.open > maxPerIP || !source.connect()) return fail(peer, 'rate');
    peers.add(peer);
    peer.deadline = setTimeout(() => fail(peer, 'invalid'), handshakeMs);
    const control = bucket(32, 8);
    ws.on('pong', () => {
      if (!control()) return fail(peer, 'rate');
      peer.alive = true;
    });
    ws.on('ping', () => { if (!control()) fail(peer, 'rate'); });
    ws.on('message', (data, binary) => {
      if (!peers.has(peer) || ws.readyState !== WebSocket.OPEN) return;
      if (binary !== Boolean(peer.room)) return fail(peer, 'invalid');
      if (!peer.room) enter(peer, data);
      else route(peer, data);
    });
  }

  server.on('upgrade', (req, socket, head) => {
    if (stopping || req.url !== '/room') {
      socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      return;
    }
    const ip = clientAddress(req, trustProxy);
    wss.handleUpgrade(req, socket, head, ws => connected(ws, sourceFor(ip)));
  });
  const heartbeat = setInterval(() => {
    for (const peer of peers) {
      if (!peer.alive || peer.ws.bufferedAmount >= disconnectAt) {
        remove(peer);
        peer.ws.terminate();
      } else if (peer.ws.readyState === WebSocket.OPEN) {
        peer.alive = false;
        peer.ws.ping();
      }
    }
    const cutoff = performance.now() - 120000;
    for (const [ip, source] of sources) {
      if (!source.open && source.last < cutoff) sources.delete(ip);
    }
  }, pingMs);
  heartbeat.unref();

  function close() {
    if (stopping) return;
    stopping = true;
    clearInterval(heartbeat);
    for (const peer of peers) fail(peer, 'closed');
    wss.close();
    server.close();
    server.closeIdleConnections?.();
  }
  return { server, close };
}

module.exports = { createRelay };

if (require.main === module) {
  const { HOST = '127.0.0.1', PORT = '28427', TLS_CERT, TLS_KEY, TRUST_PROXY } = process.env;
  const port = Number(PORT);
  try {
    if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('Invalid port');
    const relay = createRelay({ cert: TLS_CERT, key: TLS_KEY, trustProxy: TRUST_PROXY === '1' });
    relay.server.on('error', () => {
      console.error('Room relay could not listen.');
      relay.close();
      process.exitCode = 1;
    });
    relay.server.listen(port, HOST, () => {
      console.log(`Room relay ready on port ${port} (${TLS_CERT ? 'WSS' : 'WS'}).`);
    });
    process.once('SIGINT', relay.close);
    process.once('SIGTERM', relay.close);
  } catch {
    console.error('Room relay configuration error. Check PORT, TLS_CERT and TLS_KEY.');
    process.exitCode = 1;
  }
}
