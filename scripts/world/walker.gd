# LinguaRoam, free software. Copyright (C) 2026 LinguaRoam contributors.
# Licensed under the GNU General Public License, version 3 or later. See the LICENSE file.
# SPDX-License-Identifier: GPL-3.0-or-later
## A person who walks along a fixed path (a passenger getting off the train, or getting on it).
## A passenger who gets off stays where the path ends, in the square, and is only taken away once they are out of
## sight (0.9.59: they used to vanish where the path ended, in full view). A passenger getting on walks into the train.
extends Node3D

const CuteCharacter := preload("res://scripts/world/cute_character.gd")
const Obstacles := preload("res://scripts/world/obstacles.gd")
const OUT_OF_SIGHT := 520.0     # an idle passenger is taken away only this far off, beyond the farthest view (camera.far, 0.9.59)

var path: Array = []
var speed := 1.5
var character: CuteCharacter
var boards := false             # a passenger getting on the train: gone once they reach its door (world.gd _passengers)
var _i := 0
var _skip: Array[RID] = []      # nothing is ignored by the scenery check (walkers have no body of their own)


func setup(look: Dictionary, points: Array) -> void:
	path = points
	position = points[0]
	speed = randf_range(1.3, 1.9)
	character = CuteCharacter.new()
	add_child(character)
	character.build(look)


## Physics step, so the scenery check (obstacles.gd) can query the physics space (0.9.62).
func _physics_process(delta: float) -> void:
	if _i >= path.size():
		if boards:
			queue_free()       # they have got on the train
			return
		# 0.9.59: someone who got off stands about where they ended up, and is not removed while you can see them
		if not is_in_group("idle_passenger"):
			add_to_group("idle_passenger")
			character.walking = false
		var cam := get_viewport().get_camera_3d()
		if cam != null and global_position.distance_to(cam.global_position) > OUT_OF_SIGHT:
			queue_free()
		return
	var target: Vector3 = path[_i]
	var to := target - position
	if to.length() < 0.1:
		_i += 1
		return
	var flat := Vector3(to.x, 0, to.z)
	if flat.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), delta * 8.0)
	var step: Vector3 = to.normalized() * minf(to.length(), speed * delta)
	# Scenery in the way: slide along one axis if that is clear, otherwise stand and wait for it to be (0.9.62)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var here := global_position
	if Obstacles.refuses(space, here, here + step, _skip):
		var along_x := Vector3(step.x, 0.0, 0.0)
		var along_z := Vector3(0.0, 0.0, step.z)
		if not Obstacles.refuses(space, here, here + along_x, _skip):
			step = along_x
		elif not Obstacles.refuses(space, here, here + along_z, _skip):
			step = along_z
		else:
			character.walking = false
			return
	position += step
	character.walking = true
