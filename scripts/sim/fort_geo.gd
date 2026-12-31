extends RefCounted
## Pure world-space obstacle bounds shared by simulation, server, and client view.

const BRIDGE := 8
const CRATES := [0, 1, 2, 6, 7, 11, 12, 13]
const PETALS := [14, 15]
const BLOCKS := [
	# Open south lane, one freestanding box and one stepped double stack.
	AABB(Vector3(-5.8, 0, 7.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(5.7, 0, 9.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(5.7, 2.6, 9.2), Vector3(2.6, 2.6, 2.6)),
	# The front stair faces the court, with a 2.4 m gap in the parapet.
	# A second stair, an outer ridge and a spring give three flanking routes.
	AABB(Vector3(-16.9, 0, -6.5), Vector3(6.6, 4.25, 8.4)),
	AABB(Vector3(-11.25, 4.25, -6.5), Vector3(.95, 1.85, 3.1)),
	AABB(Vector3(-11.25, 4.25, -1.), Vector3(.95, 1.85, 2.9)),
	AABB(Vector3(-10.3, 0, -3.5), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(-16., 0, 1.9), Vector3(2.6, 2.6, 2.6)),
	# Full-width piers close the tight wedges below the raised approaches.
	AABB(Vector3(12.35, 2.76, -6.25), Vector3(3.3, .59, 12.5)),
	AABB(Vector3(12.35, -.65, -5.45), Vector3(3.3, 3.41, 2.19)),
	AABB(Vector3(12.35, -.65, 3.26), Vector3(3.3, 3.41, 2.19)),
	# Two offsets on the north approach, and the lower southern step.
	AABB(Vector3(-8.7, 0, -11.35), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(3.1, 0, 9.2), Vector3(2.6, 2.6, 2.6)),
	AABB(Vector3(4.2, 0, -10.), Vector3(2.6, 2.6, 2.6)),
	# Two staggered wings embedded in the north slope. The higher left
	# wall protects the crest, while the lower right is a jumping perch.
	AABB(Vector3(-4.45, 2.25, -15.70), Vector3(3.15, 3.33, 1.24)),
	AABB(Vector3(1.30, 1.70, -14.90), Vector3(3.15, 3.40, 1.24)),
]
