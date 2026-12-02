extends Node3D
const N: int = 333
const HALF_WIDTH: float = 8.5
const SECRET_START: int = 137
const SECRET_END: int = 162
const JUMP_INDEX: int = 86
const JUMP_TRIGGER_RADIUS: float = 4.0
var road_points: Array[Vector3] = []

func _ready() -> void:
	var roads: Node3D = $RoadSegments_EDIT_ME
	for i in range(N):
		road_points.append(roads.get_node("Road_%03d" % i).global_position)
	_align_elevated_props()
	_build_continuous_barriers()
	_build_mountain_banks()
	_build_secret_route()
	_style_road_like_mountain()

func get_road_height(world_pos: Vector3) -> float:
	var best: float = INF
	var elevation: float = 0.0
	var p := Vector2(world_pos.x, world_pos.z)
	for i in range(N):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % N]
		var start := Vector2(a.x, a.z)
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var t: float = clampf((p - start).dot(edge) / maxf(0.001, edge.length_squared()), 0.0, 1.0)
		var dist: float = p.distance_squared_to(start + edge * t)
		if dist < best:
			best = dist
			elevation = lerpf(a.y, b.y, t)
	return elevation

# Keep raised roadside structures on the actual track level, not in mid-air.
# Trees/rocks on the valley floor stay untouched.
# The kart queries this local slope to pitch its visual model.
func get_road_slope(world_pos: Vector3) -> float:
	var nearest: float = INF
	var result: float = 0.0
	var p: Vector2 = Vector2(world_pos.x, world_pos.z)
	for i in range(N):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % N]
		var edge: Vector2 = Vector2(b.x - a.x, b.z - a.z)
		var t: float = clampf((p - Vector2(a.x, a.z)).dot(edge) / maxf(edge.length_squared(), 0.001), 0.0, 1.0)
		var distance: float = p.distance_squared_to(Vector2(a.x, a.z) + edge * t)
		if distance < nearest:
			nearest = distance
			result = atan2(b.y - a.y, maxf(edge.length(), 0.001))
	return clampf(result, -0.3, 0.3)

# Original Map has no jump; its road remains fully drivable.
func get_jump_launch(_world_pos: Vector3, _forward: Vector3) -> bool:
	return false

func _style_road_like_mountain() -> void:
	var asphalt: StandardMaterial3D = StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.18, 0.20, 0.23)
	asphalt.roughness = 0.95
	asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roads: Node = get_node_or_null("RoadSegments_EDIT_ME")
	if roads == null:
		return
	for piece in roads.get_children():
		if piece is MeshInstance3D and piece.name.begins_with("Road_"):
			(piece as MeshInstance3D).material_override = asphalt

func _align_elevated_props() -> void:
	for path in ["ScenicAssets_EDIT_ME/RaceStructures", "ScenicAssets_EDIT_ME/TunnelEntrance", "ScenicAssets_EDIT_ME/SecretEntrance"]:
		var group: Node = get_node_or_null(path)
		if group == null:
			continue
		for child in group.get_children():
			if not child is Node3D:
				continue
			var obj: Node3D = child as Node3D
			var nearest_dist: float = INF
			for point in road_points:
				var d: float = Vector2(obj.global_position.x - point.x, obj.global_position.z - point.z).length()
				nearest_dist = minf(nearest_dist, d)
			if nearest_dist < 20.0:
				var road_y: float = get_road_height(obj.global_position)
				# Only correct obviously floating elevated props; leave overhead banners alone.
				if obj.position.y > 1.0 and obj.position.y > road_y + 1.5:
					obj.position.y = road_y + 0.15

func _build_continuous_barriers() -> void:
	var old := get_node_or_null("AdventureFeatures_EDIT_ME/GuardRails")
	if old != null:
		old.visible = false
	var root := Node3D.new()
	root.name = "ContinuousRails_RUNTIME"
	add_child(root)
	for i in range(N):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % N]
		var direction: Vector3 = b - a
		var flat := Vector3(direction.x, 0.0, direction.z).normalized()
		var right := Vector3(-flat.z, 0.0, flat.x)
		var length: float = direction.length() + 0.22
		var yaw: float = atan2(-direction.x, -direction.z)
		var pitch: float = atan2(direction.y, maxf(0.001, Vector2(direction.x, direction.z).length()))
		for side in [-1.0, 1.0]:
			var middle: Vector3 = (a + b) * 0.5 + right * float(HALF_WIDTH) * side + Vector3.UP * 0.7
			var gate: bool = (i == SECRET_START and side > 0.0) or (i == SECRET_END and side < 0.0)
			var body := StaticBody3D.new()
			body.name = "BreakableGate" if gate else "BarrierCollision"
			body.position = middle
			body.rotation = Vector3(pitch, yaw, 0.0)
			body.set_meta("breakable", gate)
			root.add_child(body)
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.65, 1.35, length)
			mesh.mesh = box
			var material := StandardMaterial3D.new()
			material.albedo_color = Color(1.0, 0.72, 0.12) if gate else (Color(0.92, 0.18, 0.12) if i % 6 < 3 else Color(0.94, 0.94, 0.88))
			mesh.material_override = material
			body.add_child(mesh)
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = box.size
			collision.shape = shape
			body.add_child(collision)

func _build_mountain_banks() -> void:
	var root := Node3D.new()
	root.name = "MountainSlopes_RUNTIME"
	add_child(root)
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.38, 0.42, 0.33)
	for i in range(0, N, 2):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 2) % N]
		var delta := b - a
		var flat := Vector3(delta.x, 0.0, delta.z).normalized()
		var right := Vector3(-flat.z, 0.0, flat.x)
		var yaw := atan2(-delta.x, -delta.z)
		for side in [-1.0, 1.0]:
			var slope := MeshInstance3D.new()
			slope.name = "Hillside"
			slope.position = (a + b) * 0.5 + right * side * 17.0 + Vector3(0, -1.6, 0)
			slope.rotation = Vector3(atan2(delta.y, maxf(0.001, Vector2(delta.x, delta.z).length())), yaw, 0.0)
			var mesh := BoxMesh.new()
			mesh.size = Vector3(17.0, 3.2, delta.length() + 0.4)
			slope.mesh = mesh
			slope.material_override = rock
			root.add_child(slope)

func _build_secret_route() -> void:
	var root := Node3D.new()
	root.name = "SecretShortcut_RUNTIME"
	add_child(root)
	var a: Vector3 = road_points[SECRET_START]
	var b: Vector3 = road_points[SECRET_END]
	var vec := b - a
	var length: float = vec.length()
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color(0.43, 0.29, 0.16)
	var count: int = maxi(2, int(ceil(length / 4.0)))
	for k in range(count):
		var t: float = (float(k) + 0.5) / float(count)
		var tile := MeshInstance3D.new()
		tile.name = "SecretDirt_%02d" % k
		tile.position = a.lerp(b, t) + Vector3.UP * 0.15
		tile.rotation.y = atan2(-vec.x, -vec.z)
		var box := BoxMesh.new()
		box.size = Vector3(6.5, 0.2, length / count + 0.2)
		tile.mesh = box
		tile.material_override = dirt
		root.add_child(tile)

func break_gate(gate: StaticBody3D) -> void:
	if not is_instance_valid(gate) or not bool(gate.get_meta("breakable", false)):
		return
	gate.set_meta("breakable", false)
	var pieces := Node3D.new()
	pieces.name = "GateDebris"
	pieces.global_position = gate.global_position
	get_tree().current_scene.add_child(pieces)
	pieces.global_position = gate.global_position
	var base_color := StandardMaterial3D.new()
	base_color.albedo_color = Color(1.0, 0.68, 0.12)
	for i in range(8):
		var bit := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.22, 0.22, 0.36)
		bit.mesh = cube
		bit.material_override = base_color
		bit.position = Vector3(randf_range(-1.0, 1.0), randf_range(0.0, 1.4), randf_range(-1.4, 1.4))
		pieces.add_child(bit)
	var tween := create_tween()
	tween.tween_property(pieces, "scale", Vector3(1.6, 0.1, 1.6), 0.55)
	tween.tween_callback(pieces.queue_free)
	gate.queue_free()


# Shared road-centre queries for safe kart respawning.
func get_road_distance(pos: Vector3) -> float:
	if road_points.size() < 2:
		return 0.0
	var best: float = INF
	var p := Vector2(pos.x, pos.z)
	for i in range(road_points.size()):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % road_points.size()]
		var origin := Vector2(a.x, a.z)
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var u: float = clampf((p - origin).dot(edge) / maxf(edge.length_squared(), 0.001), 0.0, 1.0)
		best = minf(best, p.distance_to(origin + edge * u))
	return best

func get_safe_road_transform(pos: Vector3) -> Transform3D:
	if road_points.size() < 2:
		return Transform3D.IDENTITY
	var best: float = INF
	var centre := road_points[0]
	var direction := Vector3.FORWARD
	var p := Vector2(pos.x, pos.z)
	for i in range(road_points.size()):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % road_points.size()]
		var origin := Vector2(a.x, a.z)
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var u: float = clampf((p - origin).dot(edge) / maxf(edge.length_squared(), 0.001), 0.0, 1.0)
		var distance: float = p.distance_squared_to(origin + edge * u)
		if distance < best:
			best = distance
			centre = a.lerp(b, u)
			direction = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var result := Transform3D.IDENTITY
	result.origin = centre + Vector3.UP * 0.85
	result.basis = Basis(Vector3.UP, atan2(-direction.x, -direction.z))
	return result


# Find a point BACK along the actual road, rather than moving in a straight line.
func get_safe_road_transform_back(pos: Vector3, back_distance: float = 7.0) -> Transform3D:
	if road_points.size() < 2:
		return get_safe_road_transform(pos)
	var best: float = INF
	var best_i: int = 0
	var best_u: float = 0.0
	var p := Vector2(pos.x, pos.z)
	for i in range(road_points.size()):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % road_points.size()]
		var start := Vector2(a.x, a.z)
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var u: float = clampf((p - start).dot(edge) / maxf(edge.length_squared(), 0.001), 0.0, 1.0)
		var d: float = p.distance_squared_to(start + edge * u)
		if d < best:
			best = d
			best_i = i
			best_u = u
	var remaining: float = maxf(0.0, back_distance)
	var i: int = best_i
	var u: float = best_u
	for step in range(road_points.size() + 1):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i + 1) % road_points.size()]
		var segment_length: float = Vector2(b.x - a.x, b.z - a.z).length()
		var available: float = u * segment_length
		if remaining <= available and segment_length > 0.001:
			u -= remaining / segment_length
			break
		remaining -= available
		i = (i - 1 + road_points.size()) % road_points.size()
		u = 1.0
	var a: Vector3 = road_points[i]
	var b: Vector3 = road_points[(i + 1) % road_points.size()]
	var centre: Vector3 = a.lerp(b, u)
	var direction: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var result := Transform3D.IDENTITY
	result.origin = centre + Vector3.UP * 0.85
	result.basis = Basis(Vector3.UP, atan2(-direction.x, -direction.z))
	return result
