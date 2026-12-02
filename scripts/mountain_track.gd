
extends Node3D

const WIDTH: float = 8.5
const STEPS: int = 16
const POINTS: Array[Vector3] = [
	Vector3(-95,7,30),Vector3(-155,15,-35),Vector3(-205,29,-120),
	Vector3(-175,48,-210),Vector3(-80,62,-255),Vector3(45,56,-245),
	Vector3(150,41,-195),Vector3(205,26,-105),Vector3(195,16,10),
	Vector3(135,24,95),Vector3(35,19,155),Vector3(-75,9,135)
]
var road_points: Array[Vector3] = []
var jump_index: int = 0
const GAP_SEGMENTS: int = 4
const BOOST_SEGMENTS: int = 2
const BOOST_SPEED: float = 65.0
const PIT_DEPTH: float = 33.0


func _ready() -> void:
	for i in range(POINTS.size()):
		for j in range(STEPS):
			var t: float = float(j) / float(STEPS)
			var pt: Vector3 = _catmull(POINTS[posmod(i-1,POINTS.size())],POINTS[i],POINTS[(i+1)%POINTS.size()],POINTS[(i+2)%POINTS.size()],t)
			# Extend the winding route while preserving the current mountain profile.
			pt.x *= 2.1
			pt.z *= 2.1
			road_points.append(pt)
	jump_index = int(road_points.size() * 0.43)
	_build_surface()
	_build_hills()
	_build_rails()
	_build_jump()
	_build_boost()
	_build_pit()
	_build_valley()
	_build_scenery()
	_build_landmarks()

func _catmull(p0: Vector3,p1: Vector3,p2: Vector3,p3: Vector3,t: float) -> Vector3:
	var t2: float = t*t
	var t3: float = t2*t
	return 0.5*((2.0*p1)+(-p0+p2)*t+(2.0*p0-5.0*p1+4.0*p2-p3)*t2+(-p0+3.0*p1-3.0*p2+p3)*t3)

func _right(i: int) -> Vector3:
	var d: Vector3 = (road_points[(i+1)%road_points.size()]-road_points[posmod(i-1,road_points.size())]).normalized()
	return Vector3(-d.z,0,d.x).normalized()

func get_spawn_transform(i: int) -> Transform3D:
	var d: Vector3 = (road_points[2]-road_points[0]).normalized()
	var t: Transform3D = Transform3D.IDENTITY
	t.origin = road_points[0] - d * (float(i)*4.0) + _right(0)*((float(i%2)-0.5)*3.0) + Vector3.UP*0.75
	t.basis = Basis(Vector3.UP,atan2(-d.x,-d.z))
	return t

func _nearest(pos: Vector3) -> Vector3:
	var best: float = INF
	var selected: Vector3 = road_points[0]
	var query: Vector2 = Vector2(pos.x,pos.z)
	for i in range(road_points.size()):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i+1)%road_points.size()]
		var edge: Vector2 = Vector2(b.x-a.x,b.z-a.z)
		var t: float = clampf((query-Vector2(a.x,a.z)).dot(edge)/maxf(edge.length_squared(),0.001),0.0,1.0)
		var hit: Vector3 = a.lerp(b,t)
		var dist: float = query.distance_squared_to(Vector2(hit.x,hit.z))
		if dist<best:
			best=dist
			selected=hit
	return selected

func get_road_height(pos: Vector3) -> float:
	return _nearest(pos).y

func get_road_slope(pos: Vector3) -> float:
	var best: float = INF
	var pitch: float = 0.0
	for i in range(road_points.size()):
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i+1)%road_points.size()]
		var dist: float = Vector2(pos.x-a.x,pos.z-a.z).length_squared()
		if dist<best:
			best=dist
			var d: Vector3 = b-a
			pitch=atan2(d.y,Vector2(d.x,d.z).length())
	return clampf(pitch,-0.3,0.3)

func get_jump_launch(pos: Vector3, forward: Vector3) -> bool:
	# Detect the launch across the full road width, just before the canyon.
	var a: Vector3 = road_points[jump_index]
	var b: Vector3 = road_points[(jump_index + 1) % road_points.size()]
	var flat: Vector2 = Vector2(b.x - a.x, b.z - a.z).normalized()
	var offset: Vector2 = Vector2(pos.x - a.x, pos.z - a.z)
	var along: float = offset.dot(flat)
	var across: float = absf(offset.cross(flat))
	var heading: Vector2 = Vector2(forward.x, forward.z).normalized()
	return along >= -12.0 and along <= 3.0 and across <= WIDTH + 1.0 and heading.dot(flat) > 0.35

func get_boost_speed(pos: Vector3, forward: Vector3) -> float:
	var nearest: float = INF
	var facing: float = 0.0
	for k in range(1, 2):
		var idx: int = posmod(jump_index-k,road_points.size())
		var a: Vector3 = road_points[idx]
		var b: Vector3 = road_points[(idx+1)%road_points.size()]
		var edge: Vector2 = Vector2(b.x-a.x,b.z-a.z)
		var q: Vector2 = Vector2(pos.x-a.x,pos.z-a.z)
		var t: float = clampf(q.dot(edge)/maxf(edge.length_squared(),0.001),0.0,1.0)
		var dist: float = q.distance_to(edge*t)
		if dist<nearest and t >= 0.35 and t <= 0.80:
			nearest=dist
			facing=forward.normalized().dot((b-a).normalized())
	return BOOST_SPEED if nearest < WIDTH and facing > 0.55 else 0.0

func is_over_jump_gap(pos: Vector3) -> bool:
	var nearest: float = INF
	for k in range(GAP_SEGMENTS):
		var idx: int = (jump_index+k)%road_points.size()
		var a: Vector3 = road_points[idx]
		var b: Vector3 = road_points[(idx+1)%road_points.size()]
		var edge: Vector2 = Vector2(b.x-a.x,b.z-a.z)
		var q: Vector2 = Vector2(pos.x-a.x,pos.z-a.z)
		var t: float = clampf(q.dot(edge)/maxf(edge.length_squared(),0.001),0.0,1.0)
		nearest=minf(nearest,q.distance_to(edge*t))
	return nearest < WIDTH+2.0

func get_fall_reset_height() -> float:
	return -100.0

func get_jump_respawn_transform() -> Transform3D:
	var idx: int = posmod(jump_index-BOOST_SEGMENTS-5,road_points.size())
	var a: Vector3 = road_points[idx]
	var b: Vector3 = road_points[(idx+2)%road_points.size()]
	var d: Vector3 = (b-a).normalized()
	var t: Transform3D = Transform3D.IDENTITY
	t.origin=a+Vector3.UP*1.0
	t.basis=Basis(Vector3.UP,atan2(-d.x,-d.z))
	return t

func _mat(color: Color) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color=color
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

func _tri(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3) -> void:
	s.add_vertex(a)
	s.add_vertex(b)
	s.add_vertex(c)

func _finish(s: SurfaceTool,name: String,color: Color,collision: bool=false) -> void:
	s.generate_normals()
	var mesh: ArrayMesh = s.commit()
	var obj: MeshInstance3D = MeshInstance3D.new()
	obj.name=name
	obj.mesh=mesh
	obj.material_override=_mat(color)
	add_child(obj)
	if collision:
		var body: StaticBody3D = StaticBody3D.new()
		body.name=name+"Collision"
		add_child(body)
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape=mesh.create_trimesh_shape()
		body.add_child(shape)

func _build_surface() -> void:
	var s: SurfaceTool = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(road_points.size()):
		var j: int = (i+1)%road_points.size()
		if i >= jump_index and i < jump_index+GAP_SEGMENTS:
			continue
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[j]
		var ra: Vector3 = _right(i)*WIDTH
		var rb: Vector3 = _right(j)*WIDTH
		_tri(s,a-ra,b-rb,a+ra)
		_tri(s,a+ra,b-rb,b+rb)
	_finish(s,"ContinuousAsphalt",Color(0.18,0.20,0.23),true)

func _build_hills() -> void:
	var s: SurfaceTool = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(road_points.size()):
		var j: int = (i+1)%road_points.size()
		if i >= jump_index-2 and i < jump_index+GAP_SEGMENTS+2:
			continue
		for side in [-1.0,1.0]:
			var a: Vector3 = road_points[i]
			var b: Vector3 = road_points[j]
			var ra: Vector3 = _right(i)*side
			var rb: Vector3 = _right(j)*side
			var inner_a: Vector3 = a+ra*WIDTH
			var inner_b: Vector3 = b+rb*WIDTH
			var shoulder_a: Vector3 = a+ra*15.0+Vector3.DOWN*0.6
			var shoulder_b: Vector3 = b+rb*15.0+Vector3.DOWN*0.6
			var far_a: Vector3 = a+ra*48.0+Vector3.UP*(18.0 if side<0.0 else -25.0)
			var far_b: Vector3 = b+rb*48.0+Vector3.UP*(18.0 if side<0.0 else -25.0)
			_tri(s,inner_a,inner_b,shoulder_a)
			_tri(s,shoulder_a,inner_b,shoulder_b)
			_tri(s,shoulder_a,shoulder_b,far_a)
			_tri(s,far_a,shoulder_b,far_b)
	_finish(s,"HillsConnectedToRoad",Color(0.35,0.42,0.30))

func _build_rails() -> void:
	for i in range(road_points.size()):
		if i >= jump_index-1 and i < jump_index+GAP_SEGMENTS+1:
			continue
		var a: Vector3 = road_points[i]
		var b: Vector3 = road_points[(i+1)%road_points.size()]
		var d: Vector3 = b-a
		for side in [-1.0,1.0]:
			var body: StaticBody3D = StaticBody3D.new()
			body.name="BarrierCollision"
			body.position=(a+b)*0.5+_right(i)*side*(WIDTH+0.7)+Vector3.UP*0.75
			body.rotation=Vector3(atan2(d.y,Vector2(d.x,d.z).length()),atan2(-d.x,-d.z),0)
			add_child(body)
			var box: BoxMesh = BoxMesh.new()
			box.size=Vector3(0.55,1.4,d.length()+0.1)
			var visual: MeshInstance3D = MeshInstance3D.new()
			visual.mesh=box
			visual.material_override=_mat(Color(0.9,0.22,0.13) if i%8<4 else Color(0.9,0.9,0.85))
			body.add_child(visual)
			var shape: CollisionShape3D = CollisionShape3D.new()
			var collider: BoxShape3D = BoxShape3D.new()
			collider.size=box.size
			shape.shape=collider
			body.add_child(shape)

func _build_jump() -> void:
	var a: Vector3 = road_points[jump_index]
	var d: Vector3 = (road_points[(jump_index+1)%road_points.size()]-a).normalized()
	var right: Vector3 = Vector3(-d.z,0,d.x).normalized()
	var back: Vector3 = a-d*5.0+Vector3.UP*0.08
	var front: Vector3 = a+Vector3.UP*1.5
	var s: SurfaceTool = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tri(s,back-right*5.5,front-right*5.5,back+right*5.5)
	_tri(s,back+right*5.5,front-right*5.5,front+right*5.5)
	_finish(s,"OrangeJumpRamp",Color(1.0,0.49,0.07))

func _build_boost() -> void:
	var s: SurfaceTool = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(1,0,-1):
		var i: int = posmod(jump_index-k,road_points.size())
		var j: int = (i+1)%road_points.size()
		var a: Vector3 = road_points[i].lerp(road_points[j],0.35)+Vector3.UP*0.09
		var b: Vector3 = road_points[i].lerp(road_points[j],0.80)+Vector3.UP*0.09
		var ra: Vector3 = _right(i)*(WIDTH-1.2)
		var rb: Vector3 = _right(j)*(WIDTH-1.2)
		_tri(s,a-ra,b-rb,a+ra)
		_tri(s,a+ra,b-rb,b+rb)
	_finish(s,"CyanSpeedBoostBeforeJump",Color(0.0,0.83,0.95))

func _build_pit() -> void:
	# The gap has no roadway or road collision. A low rocky floor
	# makes the void visible; falling below it resets the kart.
	var s: SurfaceTool = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(GAP_SEGMENTS):
		var i: int = jump_index+k
		var j: int = i+1
		var a: Vector3 = road_points[i]+Vector3.DOWN*PIT_DEPTH
		var b: Vector3 = road_points[j]+Vector3.DOWN*PIT_DEPTH
		var ra: Vector3 = _right(i)*(WIDTH+13.0)
		var rb: Vector3 = _right(j)*(WIDTH+13.0)
		_tri(s,a-ra,b-rb,a+ra)
		_tri(s,a+ra,b-rb,b+rb)
	_finish(s,"DeepRockyJumpPit",Color(0.19,0.16,0.14))

func _build_valley() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "GreenValleyFloor"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(1200, 1200)
	ground.mesh = plane
	ground.position.y = -18.0
	ground.material_override = _mat(Color(0.23, 0.39, 0.22))
	add_child(ground)


# Scenery uses native meshes and a few bundled tree GLBs. No external downloads.
func _bank_height(i: int, side: float, distance: float) -> float:
	# Exact linear cross-section used by _build_hills.
	var y: float = road_points[i].y
	if distance <= WIDTH:
		return y
	if distance <= 15.0:
		return y - 0.6 * (distance - WIDTH) / (15.0 - WIDTH)
	var far_height: float = 18.0 if side < 0.0 else -25.0
	return y - 0.6 + (far_height + 0.6) * clampf((distance - 15.0) / 33.0, 0.0, 1.0)

func _build_scenery() -> void:
	# Preserve scenic mountain passes while removing floating procedural cones.
	# The reusable original-map trees are placed by _build_landmarks.
	var root: Node3D = Node3D.new()
	root.name = "MountainRockOutcrops"
	add_child(root)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11052026
	for i in range(0, road_points.size(), 12):
		for side in [-1.0, 1.0]:
			if side > 0.0 and (int(i / 24) % 3) != 1:
				continue
			var distance: float = rng.randf_range(35.0, 45.0)
			var base: Vector3 = road_points[i] + _right(i) * side * distance
			base.y = _bank_height(i, side, distance)
			var rock: MeshInstance3D = MeshInstance3D.new()
			rock.name = "RockOutcrop"
			var mesh: SphereMesh = SphereMesh.new()
			mesh.radius = 1.0
			mesh.height = 2.0
			rock.mesh = mesh
			var radius: float = rng.randf_range(7.0, 12.0)
			rock.scale = Vector3(radius, rng.randf_range(5.0, 11.0), radius * rng.randf_range(0.8, 1.3))
			rock.position = base + Vector3.UP * (rock.scale.y * 0.42)
			rock.rotation.y = rng.randf_range(0.0, TAU)
			rock.material_override = _mat(Color(0.38, 0.39, 0.36))
			root.add_child(rock)

# Original Map assets reused on the Mountain Map.
func _asset(path: String, at: Vector3, size: float, parent: Node3D) -> void:
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return
	var node: Node3D = scene.instantiate() as Node3D
	node.position = at
	node.scale = Vector3.ONE * size
	parent.add_child(node)

func _build_landmarks() -> void:
	var root: Node3D = Node3D.new()
	root.name = "OriginalMapTreesAndLandmarks"
	add_child(root)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 122026
	var tree_paths: Array[String] = ["res://assets/roads/Tree3.glb", "res://assets/roads/Tree4.glb", "res://assets/roads/tree_1_a.glb"]
	for i in range(0,road_points.size(),3):
		var a: Vector3 = road_points[i]
		for side in [-1.0,1.0]:
			var distance: float = rng.randf_range(20.0,33.0)
			var pos: Vector3 = a + _right(i)*side*distance
			pos.y = _bank_height(i, side, distance)
			_asset(tree_paths[rng.randi_range(0,2)],pos,rng.randf_range(1.5,2.8),root)
	for i in range(12,road_points.size(),24):
		var distance: float = WIDTH + 3.0
		var pos: Vector3 = road_points[i]+_right(i)*distance
		pos.y = _bank_height(i, 1.0, distance)
		_asset("res://assets/roads/lamp_1.glb",pos,1.7,root)
		var bush_distance: float = distance + 3.0
		var bush_pos: Vector3 = road_points[i]+_right(i)*bush_distance
		bush_pos.y = _bank_height(i, 1.0, bush_distance)
		_asset("res://assets/roads/bush_1.glb",bush_pos,2.0,root)
 # A bridge section supported from below, without altering road physics.
	for i in range(140,151,2):
		var pos: Vector3 = road_points[i]
		for side in [-1.0,1.0]:
			var pillar: MeshInstance3D = MeshInstance3D.new()
			var box: BoxMesh = BoxMesh.new()
			box.size = Vector3(2.5,26.0,2.5)
			pillar.mesh = box
			pillar.position = pos+_right(i)*side*(WIDTH-1.0)+Vector3.DOWN*13.0
			pillar.material_override = _mat(Color(0.44,0.44,0.46))
			root.add_child(pillar)
 # Open-ended stone tunnel arch with clearance for karts.
	var center: Vector3 = road_points[28]
	for side in [-1.0,1.0]:
		var wall: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(5.0,12.0,9.0)
		wall.mesh = box
		wall.position = center+_right(28)*side*(WIDTH+3.5)+Vector3.UP*6.0
		wall.material_override = _mat(Color(0.38,0.37,0.35))
		root.add_child(wall)
	var roof: MeshInstance3D = MeshInstance3D.new()
	var roof_box: BoxMesh = BoxMesh.new()
	roof_box.size = Vector3(WIDTH*2.0+13.0,4.0,10.0)
	roof.mesh = roof_box
	roof.position = center+Vector3.UP*14.0
	roof.material_override = _mat(Color(0.38,0.37,0.35))
	root.add_child(roof)
 # A bright waterfall outside the drivable road.
	var fall: MeshInstance3D = MeshInstance3D.new()
	var water: BoxMesh = BoxMesh.new()
	water.size = Vector3(9.0,31.0,0.5)
	fall.mesh = water
	fall.position = road_points[67]+_right(67)*-42.0+Vector3.DOWN*9.0
	fall.material_override = _mat(Color(0.25,0.73,0.93))
	root.add_child(fall)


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
