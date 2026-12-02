extends CharacterBody3D

var player_index := 0
var speed: float = 0.0
var max_speed := 23.0
var acceleration := 17.0
var friction := 12.0
var steer_rate := 2.1
var airborne: bool = false
var vertical_speed: float = 0.0
var jump_cooldown: float = 0.0
var boost_timer: float = 0.0
var pit_falling: bool = false
var boost_pad_armed: bool = true
const JUMP_IMPULSE: float = 23.0
const JUMP_GRAVITY: float = 20.0
var item_boost_timer: float = 0.0
var shield_timer: float = 0.0
var star_timer: float = 0.0
var slow_timer: float = 0.0
var spin_timer: float = 0.0
var item_button_latched: bool = false
var held_item: String = ""
var item_request: bool = false
var item_invulnerable: bool = false
var controls := {"left": false, "right": false, "gas": false, "brake": false}
# Track recovery (all maps)
var last_safe_transform: Transform3D = Transform3D.IDENTITY
var has_safe_checkpoint: bool = false
var offroad_seconds: float = 0.0
var respawn_protection: float = 0.0
var air_seconds: float = 0.0
var checkpoint_cooldown: float = 0.0
const OFFROAD_LIMIT: float = 12.0
const MAX_AIR_SECONDS: float = 3.5
const RESPAWN_DELAY: float = 1.0
const RESPAWN_BACK_DISTANCE: float = 7.0 # metres behind the last safe position

func _respawn_on_road(track: Node) -> void:
	if has_safe_checkpoint:
		global_transform = last_safe_transform
	elif track.has_method("get_safe_road_transform"):
		global_transform = track.get_safe_road_transform(global_position)
	speed = 0.0
	velocity = Vector3.ZERO
	airborne = false
	pit_falling = false
	vertical_speed = 0.0
	boost_timer = 0.0
	jump_cooldown = 1.2
	boost_pad_armed = false
	offroad_seconds = 0.0
	respawn_protection = 2.0
	air_seconds = 0.0
	checkpoint_cooldown = 1.5


func _physics_process(delta: float) -> void:
	controls = PhoneInput.get_controls(player_index)
	var item_pressed: bool = bool(controls.get("item", false)) or Input.is_key_pressed(KEY_SPACE) and player_index == 0
	item_request = item_pressed and not item_button_latched
	item_button_latched = item_pressed
	item_boost_timer = maxf(0.0, item_boost_timer - delta)
	shield_timer = maxf(0.0, shield_timer - delta)
	star_timer = maxf(0.0, star_timer - delta)
	slow_timer = maxf(0.0, slow_timer - delta)
	spin_timer = maxf(0.0, spin_timer - delta)
	respawn_protection = maxf(0.0, respawn_protection - delta)
	checkpoint_cooldown = maxf(0.0, checkpoint_cooldown - delta)
	item_invulnerable = shield_timer > 0.0 or star_timer > 0.0 or respawn_protection > 0.0
	var gas: bool = true # Auto-drive: no GO button required
	var brake: bool = Input.is_key_pressed([KEY_S, KEY_K, KEY_G, KEY_KP_5][player_index]) or bool(controls["brake"])
	var left: bool = Input.is_key_pressed([KEY_A, KEY_J, KEY_F, KEY_KP_4][player_index]) or bool(controls["left"])
	var right: bool = Input.is_key_pressed([KEY_D, KEY_L, KEY_H, KEY_KP_6][player_index]) or bool(controls["right"])
	boost_timer = maxf(0.0,boost_timer-delta)
	var item_multiplier: float = 2.0 if item_boost_timer > 0.0 else (1.5 if star_timer > 0.0 else (0.5 if slow_timer > 0.0 else 1.0))
	if brake and boost_timer <= 0.0:
		speed = move_toward(speed, 0.0, acceleration * 2.0 * delta)
	elif gas:
		speed = move_toward(speed, (max_speed if boost_timer <= 0.0 else max_speed * 2.0) * item_multiplier, acceleration * (3.0 if boost_timer > 0.0 else 1.0) * delta)
	else:
		speed = move_toward(speed, 0.0, friction * delta)
	if spin_timer > 0.0:
		left = true
		right = false
	if abs(speed) > 0.4:
		rotate_y((float(left) - float(right)) * steer_rate * delta * sign(speed) * clamp(abs(speed) / 9.0, 0.35, 1.0))
	velocity = -global_transform.basis.z * speed
	velocity.y = 0.0
	move_and_slide()
	# Arcade barrier rebound and destructible secret entry/exit.
	for i in range(get_slide_collision_count()):
		var hit: KinematicCollision3D = get_slide_collision(i)
		var other: Object = hit.get_collider()
		if other is StaticBody3D and other.name == "BreakableGate":
			var track_node: Node = get_parent().get_node_or_null("EditableTrack")
			if track_node != null and track_node.has_method("break_gate"):
				track_node.break_gate(other as StaticBody3D)
			speed *= 0.84
			break
		if other is StaticBody3D and other.name == "BarrierCollision":
			var normal: Vector3 = hit.get_normal()
			var forward: Vector3 = -global_transform.basis.z
			var reflected: Vector3 = forward.bounce(normal).normalized()
			var outward: Vector3 = (normal * 0.65 + reflected * 0.35).normalized()
			var impact: float = absf(forward.dot(normal))
			speed *= lerpf(0.9, 0.65, impact)
			velocity = outward * maxf(3.0, absf(speed) * 0.4)
			move_and_collide(velocity * delta)
			break
	var track := get_parent().get_node_or_null("EditableTrack")
	var target_height: float = 0.75
	if track != null and track.has_method("get_road_height"):
		target_height = float(track.get_road_height(global_position)) + 0.75
	# Cyan boost strip charges speed before the gap.
	if track != null and track.has_method("get_boost_speed") and not airborne:
		var boost: float = float(track.get_boost_speed(global_position,-global_transform.basis.z))
		if boost > 0.0 and boost_pad_armed:
			boost_timer = 2.6
			speed = maxf(speed,boost)
			boost_pad_armed = false
		elif boost <= 0.0:
			boost_pad_armed = true
	# Jump is a genuine ballistic arc, not a vertical teleport.
	jump_cooldown = maxf(0.0, jump_cooldown - delta)
	if not airborne and jump_cooldown <= 0.0 and track != null and track.has_method("get_jump_launch"):
		if speed > 9.0 and track.get_jump_launch(global_position, -global_transform.basis.z):
			airborne = true
			vertical_speed = JUMP_IMPULSE
			speed = maxf(speed, 65.0)
			boost_timer = 3.0
			jump_cooldown = 3.0
	if airborne:
		vertical_speed -= JUMP_GRAVITY * delta
		global_position.y += vertical_speed * delta
		if vertical_speed <= 0.0 and global_position.y <= target_height and global_position.y >= target_height - 2.0 and not (track != null and track.has_method("is_over_jump_gap") and track.is_over_jump_gap(global_position)):
			global_position.y = target_height
			vertical_speed = 0.0
			airborne = false
	else:
		if track != null and track.has_method("is_over_jump_gap") and track.is_over_jump_gap(global_position):
			airborne = true
			vertical_speed = -2.0
		else:
			global_position.y = move_toward(global_position.y, target_height, 11.0 * delta)
	# Track-safe recovery: don't mistake a normal jump for falling off the map.
	if airborne:
		air_seconds += delta
	else:
		air_seconds = 0.0
	if track != null and track.has_method("get_safe_road_transform") and not has_safe_checkpoint and not airborne:
		last_safe_transform = track.get_safe_road_transform_back(global_position, RESPAWN_BACK_DISTANCE) if track.has_method("get_safe_road_transform_back") else track.get_safe_road_transform(global_position)
		has_safe_checkpoint = true
	if track != null and track.has_method("get_road_distance") and track.has_method("get_safe_road_transform"):
		var road_distance: float = float(track.get_road_distance(global_position))
		var over_gap: bool = track.has_method("is_over_jump_gap") and bool(track.is_over_jump_gap(global_position))
		var too_low: bool = global_position.y < target_height - 8.0
		# Never save checkpoints during jumps, in gaps, or while off the road.
		if not airborne and not over_gap and not too_low and road_distance < 4.0 and checkpoint_cooldown <= 0.0:
			last_safe_transform = track.get_safe_road_transform_back(global_position, RESPAWN_BACK_DISTANCE) if track.has_method("get_safe_road_transform_back") else track.get_safe_road_transform(global_position)
			has_safe_checkpoint = true
		var offroad: bool = road_distance > (OFFROAD_LIMIT + (5.0 if airborne else 0.0))
		var failed_jump: bool = airborne and (air_seconds > MAX_AIR_SECONDS or too_low)
		if offroad or failed_jump:
			offroad_seconds += delta
		else:
			offroad_seconds = 0.0
		if offroad_seconds >= RESPAWN_DELAY or (airborne and air_seconds > MAX_AIR_SECONDS + RESPAWN_DELAY):
			_respawn_on_road(track)
	# Lean the visible kart and driver with the road, without tilting the
	# CharacterBody3D collider or changing its steering direction.
	var visual: Node3D = get_node_or_null("KartModel") as Node3D
	if visual != null:
		var desired_pitch: float = 0.0
		if track != null and track.has_method("get_road_slope"):
			desired_pitch = float(track.get_road_slope(global_position))
		if airborne:
			desired_pitch = clampf(-vertical_speed * 0.022, -0.22, 0.22)
		visual.rotation.x = lerp_angle(visual.rotation.x, desired_pitch, minf(1.0, delta * 6.0))
