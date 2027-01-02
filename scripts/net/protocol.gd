extends RefCounted
## Single source of truth for network protocol v18 opcodes, limits, and frame
## classification shared by online.gd, room.gd, snapshot_codec.gd, and authority.gd.

const VERSION := 18
const MAX_PACKET_BYTES := 4096
const FRAME_PREFIX_BYTES := 6

# Snapshot header flags byte sits at payload offset 4 (frame offset 6 + 4 = 10).
const SNAPSHOT_FLAGS_OFFSET := 4
const SNAP_FLAG_CRITICAL := 1  # winner >= 0, sweep active, or non-fight phase

# Binary wire opcodes
const HELLO := 1
const WELCOME := 2
const ROSTER := 3
const BEGIN := 4
const STATE := 5
const INPUT := 6
const CUE := 7
const OWNER := 8
const CHOICE := 10
const POLL := 11
const START_DENIED := 12
const KICK := 13
# Low-frequency reliable opcodes for Hextech mode / draft / loadout sync
const MODE_SYNC := 14
const DRAFT_OFFER := 15
const DRAFT_PICK := 16
const DRAFT_REROLL := 17
const LOADOUT_SYNC := 18

const KICK_BYTES := 11
# Prior 16 button bits include ice frame tags and point actions. Keep them
# intact and append one byte for the persistent grab intent (0/1/2).
const INPUT_GRAB_OFFSET := 36
const INPUT_BYTES := INPUT_GRAB_OFFSET + 1
const CUE_BYTES := 35
const DRAFT_PICK_BYTES := 9


static func is_droppable_state(packet: PackedByteArray) -> bool:
	if packet.size() < FRAME_PREFIX_BYTES + SNAPSHOT_FLAGS_OFFSET + 1:
		return false
	if packet[1] != STATE:
		return false
	return (packet[FRAME_PREFIX_BYTES + SNAPSHOT_FLAGS_OFFSET] & SNAP_FLAG_CRITICAL) == 0
