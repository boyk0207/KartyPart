extends Node

const KartScript = preload("res://scripts/kart.gd")
var player_count := 1
var arena: Node3D
var karts: Array[CharacterBody3D] = []
var views: Array[SubViewportContainer] = []
var hud: Label
var race_started := false
var colors := [Color.ORANGE_RED, Color.DODGER_BLUE, Color.LIME_GREEN, Color.MEDIUM_PURPLE]
var names := ["Fox", "Racer Boy", "Bear", "Racer Girl"]

func _ready() -> void:
	_make_menu()

func _make_menu() -> void:
	var ui := CanvasLayer.new()
	ui.name = "Menu"
	add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color("142c4c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var center := VBoxContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.position = Vector2(440, 180)
	center.custom_minimum_size = Vector2(400, 350)
	ui.add_child(center)
	var title := Label.new()
	title.text = "KART PARTY!"
	title.add_theme_font_size_override("font_size", 46)
	center.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Animal + Human Racers | Phase 1"
	center.add_child(subtitle)
	for i in range(1, 5):
		var b := Button.new()
		b.text = "START %d PLAYER%s" % [i, "" if i == 1 else "S"]
		b.custom_minimum_size = Vector2(320, 46)
		center.add_child(b)
		b.pressed.connect(_start.bind(i))

func _start(count: int) -> void:
	player_count = count
	get_node("Menu").queue_free()
	arena = Node3D.new()
	add_child(arena)
	_build_world()
	var layout := Control.new()
	layout.name = "ViewLayout"
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layout)
	for i in range(player_count):
		var kart := CharacterBody3D.new()
		kart.set_script(KartScript)
		kart.player_index = i
		kart.position = Vector3(-4 + i * 2.5, 0.75, 18)
		arena.add_child(kart)
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = Vector3(1.3, 1.0, 2.1)
		shape.shape = box_shape
		kart.add_child(shape)
		_add_box(kart, Vector3(1.3, 0.55, 2.1), Vector3(0, 0.15, 0), colors[i])
		_add_box(kart, Vector3(0.8, 0.7, 0.75), Vector3(0, 0.7, 0.3), Color("f4d4a5"))
		for x in [-0.8, 0.8]:
			for z in [-0.65, 0.65]:
				_add_box(kart, Vector3(0.35, 0.45, 0.5), Vector3(x, -0.18, z), Color("20232c"))
		karts.append(kart)
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layout.add_child(holder)
		views.append(holder)
		var viewport := SubViewport.new()
		viewport.size = Vector2i(640, 360)
		viewport.world_3d = get_viewport().world_3d
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		holder.add_child(viewport)
		var camera := Camera3D.new()
		camera.fov = 75
		camera.current = true
		viewport.add_child(camera)
		camera.set_meta("target", kart)
	_update_layout()
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = Label.new()
	hud.position = Vector2(12, 10)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_font_size_override("font_size", 21)
	ui.add_child(hud)
	race_started = true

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

func _build_world() -> void:
	# Edit this scene directly in Godot's 3D editor.
	var track_scene: PackedScene = load("res://scenes/tracks/editable_track.tscn")
	var track: Node3D = track_scene.instantiate()
	arena.add_child(track)

func _update_layout() -> void:
	var width := get_viewport().get_visible_rect().size.x
	var height := get_viewport().get_visible_rect().size.y
	for i in range(views.size()):
		var r: Rect2
		if player_count == 1:
			r = Rect2(0, 0, width, height)
		elif player_count == 2:
			r = Rect2(0, i * height / 2, width, height / 2)
		else:
			r = Rect2((i % 2) * width / 2, int(i / 2) * height / 2, width / 2, height / 2)
		views[i].position = r.position
		views[i].size = r.size
		views[i].get_child(0).size = Vector2i(r.size)

func _process(delta: float) -> void:
	if not race_started:
		return
	for i in range(views.size()):
		var camera: Camera3D = views[i].get_child(0).get_child(0)
		var kart: CharacterBody3D = camera.get_meta("target")
		var desired := kart.global_position + kart.global_transform.basis.z * 7 + Vector3.UP * 4
		camera.global_position = camera.global_position.lerp(desired, min(1.0, delta * 7))
		camera.look_at(kart.global_position + Vector3.UP * 0.8)
	hud.text = "KART PARTY | %d PLAYER(S) | ESC: Quit\nP1 WASD  P2 IJKL  P3 TFGH  P4 Numpad 8/4/5/6" % player_count
	if Input.is_key_pressed(KEY_ESCAPE):
		get_tree().quit()
