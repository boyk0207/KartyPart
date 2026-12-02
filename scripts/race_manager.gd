extends Node

const KART_SCENE: PackedScene = preload("res://scenes/kart.tscn")
const SplitScreen = preload("res://scripts/split_screen.gd")
var player_count: int = 1
var karts: Array[CharacterBody3D] = []
var views: Array[SubViewportContainer] = []
const LAPS_TO_WIN: int = 3
var race_seconds: float = 0.0
var race_done: bool = false
var lap_counts: Array[int] = []
var last_indices: Array[int] = []
var checkpoint_seen: Array[bool] = []
var finished_times: Array[float] = []
var results_panel: PanelContainer
var item_boxes: Array[Dictionary] = []
var hazards: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var item_labels: Array[Label] = []
var item_rng: RandomNumberGenerator = RandomNumberGenerator.new()
const ITEMS: Array[String] = ["ROCKET", "OIL", "SHIELD", "TURBO", "FREEZE", "STAR"]
var colors := [Color.ORANGE_RED, Color.DODGER_BLUE, Color.LIME_GREEN, Color.MEDIUM_PURPLE]

func _ready() -> void:
	player_count = clampi(GameSession.player_count, 1, 4)
	_setup_track_and_lighting()
	for i in range(player_count):
		var kart: CharacterBody3D = KART_SCENE.instantiate() as CharacterBody3D
		kart.player_index = GameSession.player_slots[i]
		kart.position = Vector3(-95.000 + i * 2.2, 0.75, 30.000)
		var track := $Arena.get_node_or_null("EditableTrack")
		if track != null and track.has_method("get_road_height"):
			kart.position.y = track.get_road_height(kart.position) + 0.75
		if track != null and track.has_method("get_spawn_transform"):
			kart.transform = track.get_spawn_transform(i)
		else:
			kart.rotation.y = 5.850428
		$Arena.add_child(kart)
		var visual := Node3D.new()
		visual.name = "KartModel"
		kart.add_child(visual)
		var model_paths := [
			"res://assets/karts/mkt-wild-wing/BodyK_WildStar_Prefab.fbx",
			"res://assets/karts/mkt-badwagon/BodyK_BeatD_Prefab.fbx",
			"res://assets/karts/mkt-bruiser/BodyK_Warubidel_Prefab.fbx",
			"res://assets/karts/mkt-dozer-dasher/BodyK_Bulldozer_Prefab.fbx"
		]
		var imported := load(model_paths[GameSession.selected_cars[kart.player_index]]) as PackedScene
		if imported != null:
			var model := imported.instantiate() as Node3D
			if model != null:
				visual.add_child(model)
				# Imported FBX forward axes differ from Godot kart forward (-Z).
				model.rotation.y = PI
				# Fit imported FBX to kart size regardless of source unit scale.
				var bounds: AABB = _get_model_bounds(model)
				var longest: float = maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
				if longest > 0.001:
					model.scale = Vector3.ONE * (2.5 / longest)
					model.position = -(bounds.position + bounds.size * 0.5) * model.scale.x
					model.position.y += 0.35
				else:
					model.scale = Vector3.ONE * 0.8
		else:
			push_warning("Kart FBX failed to import: " + model_paths[i])
			_build_fallback_kart(visual, colors[i])
		# Small character driver from the supplied Kenney GLB pack.
		var driver_paths := [
			"res://assets/characters/character-male-a.glb",
			"res://assets/characters/character-female-b.glb",
			"res://assets/characters/character-male-c.glb",
			"res://assets/characters/character-female-d.glb"
		]
		var driver_scene: PackedScene = load(driver_paths[GameSession.selected_cars[kart.player_index]]) as PackedScene
		if driver_scene != null:
			var driver: Node3D = driver_scene.instantiate() as Node3D
			driver.name = "Driver"
			visual.add_child(driver)
			driver.position = Vector3(0.0, 0.55, 0.15)
			driver.rotation.y = PI
			driver.scale = Vector3.ONE * 0.55
		karts.append(kart)
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$ViewLayout.add_child(holder)
		views.append(holder)
		var viewport := SubViewport.new()
		viewport.size = Vector2i(640, 360)
		viewport.world_3d = get_viewport().world_3d
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		holder.add_child(viewport)
		var camera := Camera3D.new()
		camera.fov = 75.0
		camera.current = true
		viewport.add_child(camera)
		camera.set_meta("target", kart)
	for i in range(player_count):
		lap_counts.append(1)
		last_indices.append(0)
		checkpoint_seen.append(false)
		finished_times.append(-1.0)
	_build_results_ui()
	_setup_items()
	arrange_views()
	get_viewport().size_changed.connect(arrange_views)

func _setup_track_and_lighting() -> void:
	var current: Node = $Arena.get_node_or_null("EditableTrack")
	if current != null:
		current.queue_free()
		$Arena.remove_child(current)
	var path: String = "res://scenes/tracks/mountain_track.tscn" if GameSession.selected_map == "mountain" else "res://scenes/tracks/editable_track.tscn"
	var packed: PackedScene = load(path) as PackedScene
	if packed != null:
		var track: Node3D = packed.instantiate() as Node3D
		track.name = "EditableTrack"
		$Arena.add_child(track)
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "BrightWorld"
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.48, 0.72, 0.94)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.94, 1.0)
	env.ambient_light_energy = 1.1
	world.environment = env
	$Arena.add_child(world)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.7
	$Arena.add_child(sun)

func arrange_views() -> void:
	SplitScreen.arrange(views, player_count, get_viewport().get_visible_rect().size)

func _process(delta: float) -> void:
	_update_items(delta)
	if not race_done:
		race_seconds += delta
		_update_race_progress()
	for holder in views:
		var camera: Camera3D = holder.get_child(0).get_child(0) as Camera3D
		var kart: CharacterBody3D = camera.get_meta("target") as CharacterBody3D
		var desired: Vector3 = kart.global_position + kart.global_transform.basis.z * 5.0 + Vector3.UP * 2.7
		if camera.global_position.distance_to(desired) > 28.0:
			camera.global_position = desired
		else:
			camera.global_position = camera.global_position.lerp(desired, minf(1.0, delta * 7.0))
		camera.look_at(kart.global_position + Vector3.UP * 0.95)
	var standings: Array[int] = []
	for i in range(player_count):
		standings.append(i)
	standings.sort_custom(func(a: int, b: int) -> bool:
		if finished_times[a] >= 0.0 and finished_times[b] >= 0.0:
			return finished_times[a] < finished_times[b]
		if finished_times[a] >= 0.0:
			return true
		if finished_times[b] >= 0.0:
			return false
		return _progress_score(a) > _progress_score(b))
	var info: String = "TIME %02d:%02d | 3 LAPS | ESC: Menu" % [int(race_seconds)/60, int(race_seconds)%60]
	for rank in range(standings.size()):
		var i: int = standings[rank]
		info += "\n%d. P%d | LAP %d/3" % [rank+1,i+1,mini(lap_counts[i],3)]
		if finished_times[i] >= 0.0:
			info += " FINISH %.1fs" % finished_times[i]
	$HUD/Info.text = info
	if Input.is_key_pressed(KEY_ESCAPE):
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mesh.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	mesh.position = pos
	parent.add_child(mesh)


func _get_model_bounds(root: Node3D) -> AABB:
	var found: bool = false
	var result: AABB = AABB()
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var current: Node = pending.pop_back()
		if current is MeshInstance3D:
			var mesh_node: MeshInstance3D = current as MeshInstance3D
			if mesh_node.mesh != null:
				var local_bounds: AABB = mesh_node.mesh.get_aabb()
				var transform_to_root: Transform3D = root.global_transform.affine_inverse() * mesh_node.global_transform
				var transformed: AABB = transform_to_root * local_bounds
				if not found:
					result = transformed
					found = true
				else:
					result = result.merge(transformed)
		for child in current.get_children():
			pending.append(child)
	return result

func _build_fallback_kart(parent: Node3D, color: Color) -> void:
	# Detailed procedural fallback, only used if FBX import fails.
	_add_box(parent, Vector3(1.4, 0.35, 2.2), Vector3(0, 0.0, 0), color)
	_add_box(parent, Vector3(1.0, 0.48, 1.0), Vector3(0, 0.36, 0.2), color.darkened(0.2))
	_add_box(parent, Vector3(1.2, 0.13, 0.35), Vector3(0, 0.05, -1.12), Color(0.1, 0.1, 0.12))
	for x in [-0.84, 0.84]:
		for z in [-0.7, 0.7]:
			var wheel: MeshInstance3D = MeshInstance3D.new()
			var cylinder: CylinderMesh = CylinderMesh.new()
			cylinder.top_radius = 0.32
			cylinder.bottom_radius = 0.32
			cylinder.height = 0.24
			wheel.mesh = cylinder
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(x, -0.12, z)
			var tire: StandardMaterial3D = StandardMaterial3D.new()
			tire.albedo_color = Color(0.08, 0.08, 0.09)
			wheel.material_override = tire
			parent.add_child(wheel)

func _progress_score(i: int) -> float:
	var track: Node = $Arena.get_node_or_null("EditableTrack")
	if track == null or track.get("road_points") == null:
		return float(lap_counts[i])
	var points: Array = track.road_points
	return float(lap_counts[i]-1) + float(last_indices[i])/float(maxi(1,points.size()))

func _update_race_progress() -> void:
	var track: Node = $Arena.get_node_or_null("EditableTrack")
	if track == null or track.get("road_points") == null:
		return
	var points: Array = track.road_points
	if points.size() < 20:
		return
	var n: int = points.size()
	for i in range(player_count):
		if finished_times[i] >= 0.0:
			continue
		var nearest: int = 0
		var best: float = INF
		for j in range(n):
			var p: Vector3 = points[j]
			var d: Vector2 = Vector2(karts[i].global_position.x-p.x,karts[i].global_position.z-p.z)
			var distance: float = d.length_squared()
			if distance < best:
				best = distance
				nearest = j
		if best > 2000.0:
			continue
		if nearest > int(n*0.52) and nearest < int(n*0.85):
			checkpoint_seen[i] = true
		# Count only a forward finish-line crossing after the far-side checkpoint.
		if last_indices[i] > int(n*0.88) and nearest < int(n*0.12) and checkpoint_seen[i]:
			lap_counts[i] += 1
			checkpoint_seen[i] = false
			if lap_counts[i] > LAPS_TO_WIN:
				finished_times[i] = race_seconds
				if not race_done:
					race_done = true
					_show_winner(i)
		last_indices[i] = nearest

func _build_results_ui() -> void:
	results_panel = PanelContainer.new()
	results_panel.name = "RaceResults"
	results_panel.visible = false
	results_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	results_panel.position = Vector2(200,130)
	results_panel.custom_minimum_size = Vector2(420,230)
	$HUD.add_child(results_panel)
	var layout: VBoxContainer = VBoxContainer.new()
	results_panel.add_child(layout)
	var title: Label = Label.new()
	title.name = "WinnerText"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",30)
	layout.add_child(title)
	var retry: Button = Button.new()
	retry.text = "RACE AGAIN"
	retry.pressed.connect(func(): get_tree().reload_current_scene())
	layout.add_child(retry)
	var menu: Button = Button.new()
	menu.text = "MAIN MENU"
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	layout.add_child(menu)

func _show_winner(player: int) -> void:
	results_panel.visible = true
	results_panel.get_node("VBoxContainer/WinnerText").text = "PLAYER %d WINS!\nTime: %.1f sec" % [player+1,race_seconds]

# Item boxes work on both tracks, using each track's road_points.
func _setup_items() -> void:
	item_rng.seed = 20261105
	var track: Node = $Arena.get_node_or_null("EditableTrack")
	if track == null or not (track.get("road_points") is Array):
		return
	var points: Array = track.road_points
	if points.is_empty():
		return
	for i in range(14, points.size(), maxi(18, int(points.size() / 14))):
		var box: MeshInstance3D = MeshInstance3D.new()
		box.name = "ItemBox_%d" % i
		var cube: BoxMesh = BoxMesh.new()
		cube.size = Vector3(2.4, 2.4, 2.4)
		box.mesh = cube
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color(0.15, 0.82, 1.0, 0.85)
		material.metallic = 0.4
		material.emission_enabled = true
		material.emission = Color(0.02, 0.28, 0.5)
		box.material_override = material
		box.position = points[i] + Vector3.UP * 2.0
		$Arena.add_child(box)
		item_boxes.append({"node": box, "cooldown": 0.0})
	for i in range(karts.size()):
		var label: Label = Label.new()
		label.text = "P%d ITEM: EMPTY" % (i+1)
		label.add_theme_font_size_override("font_size", 17)
		label.position = Vector2(950, 55 + i * 35)
		label.size = Vector2(280, 35)
		label.add_theme_color_override("font_color", Color.YELLOW)
		$HUD.add_child(label)
		item_labels.append(label)
		
func _item_hit(target: CharacterBody3D, kind: String) -> void:
	if target.item_invulnerable:
		if target.shield_timer > 0.0:
			target.shield_timer = 0.0
		return
	if kind == "FREEZE":
		target.slow_timer = 2.0
	else:
		target.spin_timer = 1.5 if kind == "OIL" else 2.0
		target.speed *= 0.4

func _use_item(i: int) -> void:
	var kart: CharacterBody3D = karts[i]
	var item: String = kart.held_item
	kart.held_item = ""
	match item:
		"SHIELD": kart.shield_timer = 5.0
		"TURBO": kart.item_boost_timer = 3.0
		"STAR": kart.star_timer = 5.0
		"FREEZE":
			for j in range(karts.size()):
				if j != i and kart.global_position.distance_to(karts[j].global_position) < 24.0:
					_item_hit(karts[j], "FREEZE")
		"OIL":
			var oil: MeshInstance3D = MeshInstance3D.new()
			oil.name = "OilTrap"
			var disk: CylinderMesh = CylinderMesh.new()
			disk.top_radius = 2.5
			disk.bottom_radius = 2.5
			disk.height = 0.06
			oil.mesh = disk
			oil.material_override = _item_mat(Color(0.08, 0.07, 0.1))
			oil.global_position = kart.global_position + kart.global_transform.basis.z * 4.0 - Vector3.UP * 0.5
			$Arena.add_child(oil)
			hazards.append({"node": oil, "owner": i, "time": 14.0})
		"ROCKET":
			var target: int = -1
			var nearest: float = INF
			for j in range(karts.size()):
				if j == i: continue
				var direction: Vector3 = karts[j].global_position - kart.global_position
				var forward: Vector3 = -kart.global_transform.basis.z
				if direction.dot(forward) > 0.0 and direction.length() < nearest:
					nearest = direction.length()
					target = j
			if target >= 0:
				var rocket: MeshInstance3D = MeshInstance3D.new()
				rocket.name = "HomingRocket"
				var sphere: SphereMesh = SphereMesh.new()
				sphere.radius = 0.7
				rocket.mesh = sphere
				rocket.material_override = _item_mat(Color.RED)
				rocket.global_position = kart.global_position + Vector3.UP * 1.3
				$Arena.add_child(rocket)
				projectiles.append({"node": rocket, "target": target, "time": 5.0})

func _item_mat(color: Color) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	return mat

func _update_items(delta: float) -> void:
	for box in item_boxes:
		var node: Node3D = box["node"]
		box["cooldown"] = maxf(0.0, float(box["cooldown"]) - delta)
		node.visible = float(box["cooldown"]) <= 0.0
		node.rotate_y(delta * 1.8)

		if not node.visible:
			continue

		for i in range(karts.size()):
			if karts[i].held_item == "" and karts[i].global_position.distance_to(node.global_position) < 3.8:
				karts[i].held_item = ITEMS[item_rng.randi_range(0, ITEMS.size() - 1)]
				box["cooldown"] = 6.0
				node.visible = false
				break

	for i in range(karts.size()):
		if karts[i].item_request and karts[i].held_item != "":
			_use_item(i)

		if i < item_labels.size():
			item_labels[i].text = "P%d ITEM: %s" % [
				i + 1,
				karts[i].held_item if karts[i].held_item != "" else "-"
			]

	for j in range(hazards.size() - 1, -1, -1):
		var h: Dictionary = hazards[j]
		h["time"] = float(h["time"]) - delta
		var oil: Node3D = h["node"]
		for i in range(karts.size()):
			if i != int(h["owner"]) and karts[i].global_position.distance_to(oil.global_position) < 3.0:
				_item_hit(karts[i], "OIL")
				h["time"] = 0.0
		if float(h["time"]) <= 0.0:
			oil.queue_free()
			hazards.remove_at(j)
	for j in range(projectiles.size()-1, -1, -1):
		var proj: Dictionary = projectiles[j]
		proj["time"] = float(proj["time"]) - delta
		var rocket: Node3D = proj["node"]
		var target: CharacterBody3D = karts[int(proj["target"])]
		var direction: Vector3 = (target.global_position + Vector3.UP - rocket.global_position).normalized()
		rocket.global_position += direction * 37.0 * delta
		if rocket.global_position.distance_to(target.global_position + Vector3.UP) < 2.0:
			_item_hit(target, "ROCKET")
			proj["time"] = 0.0
		if float(proj["time"]) <= 0.0:
			rocket.queue_free()
			projectiles.remove_at(j)
