extends CharacterBody3D

var player_index := 0
var speed := 0.0
var max_speed := 23.0
var acceleration := 17.0
var friction := 12.0
var steer_rate := 2.1
var controls := {"left": false, "right": false, "gas": false, "brake": false}

func _physics_process(delta: float) -> void:
    var gas: bool = Input.is_key_pressed([KEY_W, KEY_I, KEY_T, KEY_KP_8][player_index]) or bool(controls["gas"])
    var brake: bool = Input.is_key_pressed([KEY_S, KEY_K, KEY_G, KEY_KP_5][player_index]) or bool(controls["brake"])
    var left: bool = Input.is_key_pressed([KEY_A, KEY_J, KEY_F, KEY_KP_4][player_index]) or bool(controls["left"])
    var right: bool = Input.is_key_pressed([KEY_D, KEY_L, KEY_H, KEY_KP_6][player_index]) or bool(controls["right"])
    if gas:
        speed = move_toward(speed, max_speed, acceleration * delta)
    elif brake:
        speed = move_toward(speed, -8.0, acceleration * delta)
    else:
        speed = move_toward(speed, 0.0, friction * delta)
    if abs(speed) > 0.4:
        rotate_y((float(left) - float(right)) * steer_rate * delta * sign(speed) * clamp(abs(speed) / 9.0, 0.35, 1.0))
    velocity = -global_transform.basis.z * speed
    velocity.y = -1.0
    move_and_slide()
    position.y = 0.75
