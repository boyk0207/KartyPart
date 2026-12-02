extends Control

var status_request: HTTPRequest
var qr_request: HTTPRequest
var poll_timer: Timer
var qr_image: TextureRect
var status_label: Label
var player_labels: Array[Label] = []
var start_button: Button
var connected_players: Array[int] = []
var server_online: bool = false
var car_choices: Array[OptionButton] = []
var car_names: Array[String] = ["Wild Wing", "Badwagon", "Bruiser", "Dozer Dasher"]

func _ready() -> void:
	var test_http: HTTPRequest = HTTPRequest.new()
	add_child(test_http)

	test_http.request_completed.connect(
		func(result, response_code, headers, body):
			print("HTTP RESULT: ", result)
			print("HTTP CODE: ", response_code)
			print("SERVER DATA: ", body.get_string_from_utf8())
	)

	test_http.request("http://127.0.0.1:8765/status")
	$Center/Buttons/Subtitle.text = "SCAN ONE QR · CONNECT UP TO 4 PHONES"
	var panel: VBoxContainer = $Center/Buttons
	panel.add_theme_constant_override("separation", 12)
	qr_image = TextureRect.new()
	qr_image.custom_minimum_size = Vector2(255, 255)
	qr_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	qr_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(qr_image)
	status_label = Label.new()
	status_label.text = "Start phone_server.py to display the QR code"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(status_label)
	var players: HBoxContainer = HBoxContainer.new()
	players.alignment = BoxContainer.ALIGNMENT_CENTER
	players.add_theme_constant_override("separation", 15)
	panel.add_child(players)
	for i in range(4):
		var label: Label = Label.new()
		label.text = "P%d: Waiting" % (i + 1)
		label.add_theme_font_size_override("font_size", 17)
		players.add_child(label)
		player_labels.append(label)

		var choice: OptionButton = OptionButton.new()
		choice.custom_minimum_size = Vector2(135, 36)

		for car_name in car_names:
			choice.add_item(car_name)

		choice.select(0)
		choice.disabled = true
		panel.add_child(choice)
		car_choices.append(choice)
	start_button = Button.new()
	start_button.text = "NEXT: CHOOSE MAP"
	start_button.custom_minimum_size = Vector2(340, 56)
	start_button.disabled = true
	panel.add_child(start_button)
	start_button.pressed.connect(_start)
	status_request = HTTPRequest.new()
	add_child(status_request)
	status_request.request_completed.connect(_on_status)
	qr_request = HTTPRequest.new()
	add_child(qr_request)
	qr_request.request_completed.connect(_on_qr)
	poll_timer = Timer.new()
	poll_timer.wait_time = 0.8
	poll_timer.timeout.connect(_poll)
	add_child(poll_timer)
	poll_timer.start()
	_poll()

func _poll() -> void:
	if status_request == null:
		return

	if status_request.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return

	var err: Error = status_request.request("http://127.0.0.1:8765/status")

	if err != OK:
		print("STATUS REQUEST ERROR: ", err)

func _on_status(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_set_offline()
		return

	var data: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		_set_offline()
		return

	server_online = true
	status_label.text = "Room %s · Scan QR with phones on the same Wi-Fi" % str(data.get("room", ""))

	connected_players.clear()

	var connected: Array = data.get("connected", [])

	for i in range(4):
		var active: bool = false

		for player_id in connected:
			if int(player_id) == i:
				active = true
				break

		player_labels[i].text = "P%d: %s" % [
			i + 1,
			"Connected" if active else "Waiting"
		]

		player_labels[i].modulate = Color.GREEN if active else Color.WHITE
		if i < car_choices.size():
			car_choices[i].disabled = not active

		if active:
			connected_players.append(i)

	start_button.disabled = connected_players.is_empty()

	if connected_players.is_empty():
		start_button.text = "WAITING FOR PLAYERS"
	else:
		start_button.text = "NEXT: CHOOSE MAP (%d PLAYERS)" % connected_players.size()

	print("ACTIVE PLAYERS: ", connected_players)

	if qr_image.texture == null and qr_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		qr_request.request("http://127.0.0.1:8765/qr")

func _on_qr(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	var img: Image = Image.new()
	if img.load_png_from_buffer(body) == OK:
		qr_image.texture = ImageTexture.create_from_image(img)

func _set_offline() -> void:
	server_online = false
	status_label.text = "Server offline · Run phone_server.py"
	connected_players.clear()
	start_button.disabled = true
	start_button.text = "WAITING FOR SERVER"
	qr_image.texture = null
	for i in range(4):
		player_labels[i].text = "P%d: Waiting" % (i + 1)
		car_choices[i].disabled = true

func _start() -> void:
	if not server_online or connected_players.is_empty():
		return
	GameSession.player_count = connected_players.size()
	GameSession.player_slots = connected_players.duplicate()
	for i in range(4):
		GameSession.selected_cars[i] = car_choices[i].selected
	get_tree().change_scene_to_file("res://scenes/map_select.tscn")
