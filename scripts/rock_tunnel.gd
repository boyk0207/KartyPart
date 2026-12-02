@tool
extends Node3D
@export_range(2, 18, 1) var sections: int = 7:
	set(value):
		sections = value
		if is_inside_tree():
			_rebuild()
@export var section_length: float = 5.6
@export var inner_width: float = 19.0
@export var inner_height: float = 9.0
@export var light_enabled: bool = true

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	var old := get_node_or_null("Generated")
	if old != null:
		remove_child(old)
		old.free()
	var generated := Node3D.new()
	generated.name = "Generated"
	add_child(generated)
	if Engine.is_editor_hint():
		generated.owner = get_tree().edited_scene_root
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.31, 0.32, 0.34)
	rock.roughness = 0.95
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.50, 0.43, 0.33)
	for k in range(sections):
		var z := -float(k) * section_length
		for side in [-1.0, 1.0]:
			_block(generated, "RockWall", Vector3(side * (inner_width * 0.5 + 1.2), inner_height * 0.5, z), Vector3(2.5, inner_height + 1.5, section_length + 0.2), rock)
		_block(generated, "RockCeiling", Vector3(0, inner_height + 0.8, z), Vector3(inner_width + 5.0, 2.2, section_length + 0.2), rock)
		if k % 2 == 0:
			_block(generated, "StoneRibLeft", Vector3(-inner_width * 0.5, inner_height * 0.5, z), Vector3(0.45, inner_height, 0.5), trim)
			_block(generated, "StoneRibRight", Vector3(inner_width * 0.5, inner_height * 0.5, z), Vector3(0.45, inner_height, 0.5), trim)
			_block(generated, "StoneRibTop", Vector3(0, inner_height, z), Vector3(inner_width, 0.45, 0.5), trim)
			if light_enabled:
				var light := OmniLight3D.new()
				light.name = "WarmLamp"
				light.position = Vector3(0, inner_height - 1.0, z)
				light.light_color = Color(1.0, 0.73, 0.38)
				light.light_energy = 1.5
				light.omni_range = 13.0
				generated.add_child(light)

func _block(parent: Node3D, label: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = pos
	parent.add_child(body)
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = mat
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
