'use strict';

// Each test owns a loopback listener on an ephemeral port. No game, public
// endpoints, production certificates or external relay are needed.
const assert = require('node:assert/strict');
const { once } = require('node:events');
const fs = require('node:fs');
const http = require('node:http');
const https = require('node:https');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { test } = require('node:test');
const { WebSocket } = require('ws');
const { createRelay } = require('./relay.cjs');

const create = { op: 'create', v: 4 };
const join = (code, v = 4) => ({ op: 'join', code, v });

async function fixture(t, opts = {}) {
  const relay = createRelay(opts);
  const sockets = new Set();
  t.after(() => {
    for (const ws of sockets) ws.terminate();
    relay.close();
  });
  relay.server.listen(0, '127.0.0.1');
  await once(relay.server, 'listening');
  const port = relay.server.address().port;
  const url = `${opts.cert ? 'wss' : 'ws'}://127.0.0.1:${port}`;
  const ca = opts.cert ? fs.readFileSync(opts.cert) : undefined;

  async function connect(request, options = {}) {
    const ws = new WebSocket(url + '/room', { ca, handshakeTimeout: 2000, ...options });
    const queue = [];
    sockets.add(ws);
    ws.on('message', (data, binary) => queue.push(binary ? data : JSON.parse(data.toString())));
    const closed = new Promise(resolve => ws.once('close', code => {
      sockets.delete(ws);
      resolve(code);
    }));
    await once(ws, 'open');
    const send = value => ws.send(Buffer.isBuffer(value) ? value : JSON.stringify(value));
    if (request !== undefined && ws.readyState === WebSocket.OPEN) send(request);
    const read = async () => {
      if (!queue.length) {
        assert.notEqual(ws.readyState, WebSocket.CLOSED, 'closed without the expected message');
        await once(ws, 'message', { signal: AbortSignal.timeout(2500) });
      }
      return queue.shift();
    };
    return { ws, send, read, closed };
  }

  async function host() {
    const peer = await connect(create);
    const ready = await peer.read();
    assert.match(ready.code, /^[1-9][0-9]{5}$/);
    assert.deepEqual(ready, { op: 'ready', code: ready.code, id: 1 });
    return { ...peer, code: ready.code };
  }

  async function guest(code, id = 2, options) {
    const peer = await connect(join(code), options);
    assert.deepEqual(await peer.read(), { op: 'ready', code, id });
    return peer;
  }

  function get(route) {
    return new Promise((resolve, reject) => {
      const transport = opts.cert ? https : http;
      transport.get({ hostname: '127.0.0.1', port, path: route, ca, agent: false }, res => {
        let body = '';
        res.on('data', data => { body += data; });
        res.once('end', () => resolve([res.statusCode, body]));
      }).once('error', reject);
    });
  }
  return { connect, host, guest, get, url };
}

async function denied(peer, reason) {
  assert.deepEqual(await peer.read(), { op: 'error', reason });
  assert.equal(await peer.closed, 1008);
}

test('health is the only HTTP endpoint and only /room upgrades', async t => {
  const relay = await fixture(t);
  assert.deepEqual(await relay.get('/health'), [200, 'OK\n']);
  assert.deepEqual(await relay.get('/rooms'), [404, '']);
  assert.deepEqual(await relay.get('/room'), [404, '']);
  const bad = new WebSocket(relay.url + '/other');
  const [err] = await once(bad, 'error');
  assert.match(err.message, /404/);
});

test('hello, input, unicast, broadcast and isolation preserve every payload byte', async t => {
  const r = await fixture(t);
  const a = await r.host();
  const b = await r.guest(a.code);
  const c = await r.guest(a.code, 3);
  const other = await r.host();
  assert.notEqual(a.code, other.code);
  const d = await r.guest(other.code);
  b.send(Buffer.from([1, 1, 0x00, 0xff]));
  c.send(Buffer.from([1, 6]));
  const input = [await a.read(), await a.read()].sort(Buffer.compare);
  assert.deepEqual(input, [Buffer.from([2, 1, 0x00, 0xff]), Buffer.from([3, 6])]);
  a.send(Buffer.from([2, 2, 42]));
  assert.deepEqual(await b.read(), Buffer.from([1, 2, 42]));
  for (const op of [3, 4, 5, 7]) {
    const frame = Buffer.alloc(op === 5 ? 1200 : 16, 0xab);
    frame[0] = 0;
    frame[1] = op;
    a.send(frame);
    const expected = Buffer.from(frame);
    expected[0] = 1;
    for (const guest of [b, c]) assert.deepEqual(await guest.read(), expected);
  }
  other.send(Buffer.from([0, 7, 254]));
  assert.deepEqual(await d.read(), Buffer.from([1, 7, 254]));
  b.send(Buffer.from([1, 6]));
  assert.deepEqual(await a.read(), Buffer.from([2, 6]));
});

test('six seats, version mismatch, abandoned slots and host disconnect', async t => {
  const r = await fixture(t);
  const a = await r.host();
  await denied(await r.connect(join('000000')), 'missing');
  await denied(await r.connect(join(a.code, 3)), 'version');
  const guests = [];
  for (let id = 2; id <= 6; id++) guests.push(await r.guest(a.code, id));
  await denied(await r.connect(join(a.code)), 'full');
  guests[1].ws.terminate();
  assert.deepEqual(await a.read(), { op: 'left', id: 3 });
  a.send(Buffer.from([3, 2]));
  guests[1] = await r.guest(a.code, 3);
  a.ws.terminate();
  await Promise.all(guests.map(g => denied(g, 'closed')));
  await denied(await r.connect(join(a.code)), 'missing');
});

test('bad or missing handshake and non-numeric room codes', async t => {
  const r = await fixture(t, { handshakeMs: 120 });
  for (const data of [null, {}, { op: 'create', v: '4' }, join('12345'), join('12a456'),
    join(123456), { op: 'list', v: 4 }, Buffer.from([1, 1])]) {
    await denied(await r.connect(data), 'invalid');
  }
  const bad = await r.connect();
  bad.ws.send('{broken');
  await denied(bad, 'invalid');
  await denied(await r.connect(), 'invalid');
});

test('invalid guest frames, spoofing and second handshake only evict the offender', async t => {
  const r = await fixture(t);
  const a = await r.host();
  for (const bad of [Buffer.alloc(1), Buffer.alloc(1201), Buffer.from([0, 6]),
    Buffer.from([2, 6]), Buffer.from([1, 5]), Buffer.from([1, 7]), create]) {
    const b = await r.guest(a.code);
    b.send(bad);
    await denied(b, 'invalid');
    assert.deepEqual(await a.read(), { op: 'left', id: 2 });
  }
  const b = await r.guest(a.code);
  b.ws.close();
  assert.deepEqual(await a.read(), { op: 'left', id: 2 });
});

test('host cannot forge input, target itself or address a nonexistent seat number', async t => {
  const r = await fixture(t);
  for (const header of [[0, 1], [2, 6], [1, 2], [7, 2], [0, 8]]) {
    const a = await r.host();
    const b = await r.guest(a.code);
    a.send(Buffer.from(header));
    await denied(a, 'invalid');
    await denied(b, 'closed');
  }
});

test('server capacity and connection limits apply before creating a room', async t => {
  const r = await fixture(t, { maxRooms: 1 });
  const a = await r.host();
  await denied(await r.connect(create), 'busy');
  await r.guest(a.code);
  // A client-side close may precede the matching server-side close. Use a
  // separate listener so the rejected handshake cannot affect this check.
  const limited = await fixture(t, { maxPerIP: 2 });
  const host = await limited.host();
  await limited.guest(host.code);
  await denied(await limited.connect(), 'rate');
});

test('creation and room lookup budgets persist across reconnects', async t => {
  const r = await fixture(t);
  for (let i = 0; i < 10; i++) await r.host();
  await denied(await r.connect(create), 'rate');
  for (let i = 0; i < 20; i++) await denied(await r.connect(join('000000')), 'missing');
  await denied(await r.connect(join('000000')), 'rate');
});

test('sustained guest flood is disconnected and host may burst many cues', async t => {
  const r = await fixture(t);
  const a = await r.host();
  const b = await r.guest(a.code);
  for (let i = 0; i < 500; i++) a.send(Buffer.from([0, 7, i & 255]));
  for (let i = 0; i < 500; i++) assert.deepEqual(await b.read(), Buffer.from([1, 7, i & 255]));
  const frame = Buffer.alloc(1200);
  frame[0] = 1;
  frame[1] = 6;
  for (let i = 0; i < 85; i++) b.send(frame);
  await denied(b, 'rate');
});

test('backpressure drops only snapshots', async t => {
  const r = await fixture(t, { dropStateAt: 0 });
  const a = await r.host();
  const b = await r.guest(a.code);
  a.send(Buffer.from([0, 5]));
  a.send(Buffer.from([0, 7]));
  assert.deepEqual(await b.read(), Buffer.from([1, 7]));
});

test('a missing native pong frees the seat', async t => {
  const r = await fixture(t, { pingMs: 100 });
  const a = await r.host();
  const b = await r.guest(a.code, 2, { autoPong: false });
  assert.deepEqual(await a.read(), { op: 'left', id: 2 });
  assert.equal(await b.closed, 1006);
  await r.guest(a.code);
});

test('native HTTPS and WSS with an ephemeral local certificate', async t => {
  assert.throws(() => createRelay({ cert: 'only' }), /paired/);
  const openssl = process.env.OPENSSL || 'openssl';
  const dir = fs.mkdtempSync(path.join(__dirname, '.tls-test-'));
  const cert = path.join(dir, 'cert.pem');
  const key = path.join(dir, 'key.pem');
  t.after(() => {
    for (const file of [cert, key]) if (fs.existsSync(file)) fs.unlinkSync(file);
    fs.rmdirSync(dir);
  });
  const result = spawnSync(openssl, [
    'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1',
    '-subj', '/CN=127.0.0.1', '-addext', 'subjectAltName=IP:127.0.0.1',
    '-keyout', key, '-out', cert
  ]);
  if (result.error?.code === 'ENOENT') return t.skip('OpenSSL unavailable');
  assert.equal(result.status, 0, result.stderr?.toString());
  const r = await fixture(t, { cert, key });
  assert.deepEqual(await r.get('/health'), [200, 'OK\n']);
  const a = await r.host();
  await r.guest(a.code);
});
