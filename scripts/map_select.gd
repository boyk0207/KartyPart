extends Control

func _ready() -> void:
	$Center/Panel/Original.pressed.connect(func(): _choose("original"))
	$Center/Panel/Mountain.pressed.connect(func(): _choose("mountain"))
	$Center/Panel/Back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))

func _choose(map_id: String) -> void:
	GameSession.selected_map = map_id
	get_tree().change_scene_to_file("res://scenes/race.tscn")
