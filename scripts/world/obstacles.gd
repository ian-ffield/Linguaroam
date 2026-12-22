# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## Keeps characters out of scenery (0.9.62). A person is tested as a capsule the size of a person against the solid
## colliders (buildings, poles, benches, trees, fences, parked cars, playground frames). A step that would put them
## into one is refused. The test is a physics query, so the callers run in _physics_process.
extends RefCounted

const RADIUS := 0.25     # half a person's width
const FEET := 0.22       # the lowest point of the test, above the walking height: kerbs and paving stones do not count
const HEAD := 1.75       # the highest point of the test, a little under a grown-up's height

static var _shape: CapsuleShape3D = null
static var _query: PhysicsShapeQueryParameters3D = null


## True when a person standing with their feet at `feet` touches no solid scenery. The bodies in `skip` are ignored
## (a person's own body, and the player's).
static func clear(space: PhysicsDirectSpaceState3D, feet: Vector3, skip: Array[RID]) -> bool:
	if _query == null:
		_shape = CapsuleShape3D.new()
		_shape.radius = RADIUS
		_shape.height = HEAD - FEET
		_query = PhysicsShapeQueryParameters3D.new()
		_query.shape = _shape
		_query.collision_mask = 1
	_query.transform = Transform3D(Basis(), feet + Vector3(0.0, (FEET + HEAD) * 0.5, 0.0))
	_query.exclude = skip
	return space.intersect_shape(_query, 1).is_empty()


## True when a step from `from` to `to` must be refused: `to` is in scenery and `from` is not. A person who is already
## inside something (placed there, or left there by a change to the scenery) may still walk out of it.
static func refuses(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, skip: Array[RID]) -> bool:
	if clear(space, to, skip):
		return false
	return clear(space, from, skip)
