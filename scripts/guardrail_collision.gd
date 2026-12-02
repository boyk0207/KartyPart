extends Node3D
# Creates real collision shapes for editable visual guard rails.
func _ready() -> void:
	var rails := get_node_or_null("AdventureFeatures_EDIT_ME/GuardRails")
	if rails == null:
		return
	for visual in rails.get_children():
		if not (visual is MeshInstance3D):
			continue
		var box := visual.mesh as BoxMesh
		if box == null:
			continue
		var body := StaticBody3D.new()
		body.name = "BarrierCollision"
		visual.add_child(body)
		var shape := CollisionShape3D.new()
		var collision_box := BoxShape3D.new()
		collision_box.size = box.size
		shape.shape = collision_box
		body.add_child(shape)
