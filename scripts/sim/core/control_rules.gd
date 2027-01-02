extends RefCounted
## Each bit identifies one existing Fighter clock. Masks are local queries,
## never serialized IDs. A single effect can belong to several groups.
enum Kind {
	HIT_STUN = 1 << 0,
	WALL_STUN = 1 << 1,
	PARALYSIS = 1 << 2,
	SLOW = 1 << 3,
	FREEZE = 1 << 4,
	PULL = 1 << 5,
}

const HARD := Kind.HIT_STUN | Kind.WALL_STUN | Kind.PARALYSIS | Kind.FREEZE | Kind.PULL
const SOFT := Kind.SLOW
const ARMOR_BLOCKS := HARD | SOFT
const CLEARS_INPUT := Kind.PARALYSIS | Kind.FREEZE | Kind.PULL
# Pull is tied to the rift travel clock. Scaling it changes the distance travelled.
const SCALED := Kind.HIT_STUN | Kind.WALL_STUN | Kind.PARALYSIS | Kind.SLOW | Kind.FREEZE
