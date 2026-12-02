extends Node
# Receives local UDP packets from the bundled LAN controller server.
var socket: PacketPeerUDP = PacketPeerUDP.new()
var states: Dictionary = {}
var last_seen: Dictionary = {}

func _ready() -> void:
	var err: Error = socket.bind(9876, "127.0.0.1")
	if err != OK:
		push_warning("Phone UDP port 9876 unavailable: " + str(err))

func _process(_delta: float) -> void:
	while socket.get_available_packet_count() > 0:
		var packet: String = socket.get_packet().get_string_from_utf8()
		var obj: Variant = JSON.parse_string(packet)
		if not (obj is Dictionary):
			continue
		var player: int = int(obj.get("player", -1))
		if player < 0 or player > 3:
			continue
		states[player] = obj
		last_seen[player] = Time.get_ticks_msec()

func get_controls(player: int) -> Dictionary:
	var empty: Dictionary = {"left": false, "right": false, "gas": false, "brake": false, "item": false}
	if not last_seen.has(player) or Time.get_ticks_msec() - int(last_seen[player]) > 750:
		return empty
	var state: Dictionary = states.get(player, {})
	for key in empty.keys():
		empty[key] = bool(state.get(key, false))
	return empty
