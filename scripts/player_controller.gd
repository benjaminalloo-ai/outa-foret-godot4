extends CharacterBody3D
## Contrôleur 3e personne d'Outa :
## - Clavier français AZERTY (Z Q S D + Flèches + Shift sprint + Espace saut + E parler)
## - Souris (clic droit glisser ou clic gauche capture 360°, Échap/Tab pour libérer, molette zoom)
## - Tactile Android (joystick gauche + caméra droite + tap sur l'eau)
## - Pilotage complet du squelette riggé (AnimationPlayer : Idle / Walk / Run / Jump)

@export var walk_speed: float = 5.6
@export var sprint_speed: float = 9.8
@export var jump_velocity: float = 7.6
@export var gravity_scale: float = 20.0
@export var turn_speed: float = 11.0
@export var mouse_sensitivity: float = 0.0038

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D

var touch_move_vec: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _pitch: float = -0.26
var _target_zoom: float = 5.2
var _mouse_dragging: bool = false

var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _world_radius: float = 262.0


func _ready() -> void:
	_load_outa_model()
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	if spring_arm:
		spring_arm.spring_length = _target_zoom


func _load_outa_model() -> void:
	var scene_res = load("res://assets/models/outa_hero.glb")
	if scene_res and scene_res is PackedScene:
		var inst: Node3D = scene_res.instantiate()
		inst.rotation.y = PI
		visual_root.add_child(inst)
		_anim_player = _find_animation_player(inst)
		if _anim_player:
			for anim_name in _anim_player.get_animation_list():
				if anim_name in ["Idle", "Walk", "Run"]:
					var a: Animation = _anim_player.get_animation(anim_name)
					if a:
						a.loop_mode = Animation.LOOP_LINEAR
			_play_anim("Idle", 0.0)
	else:
		var fallback := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.38
		cap.height = 1.5
		fallback.mesh = cap
		fallback.position.y = 0.9
		visual_root.add_child(fallback)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found:
			return found
	return null


func _play_anim(anim_name: String, blend: float = 0.16, speed: float = 1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _current_anim != anim_name:
		_anim_player.play(anim_name, blend, speed)
		_current_anim = anim_name
	else:
		_anim_player.speed_scale = speed


func set_touch_move(vec: Vector2) -> void:
	touch_move_vec = vec


func add_camera_delta(delta: Vector2, sens: float = 0.0052) -> void:
	_yaw -= delta.x * sens
	_pitch = clampf(_pitch - delta.y * sens * 0.85, -1.08, 0.40)
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func request_jump() -> void:
	if is_on_floor():
		velocity.y = jump_velocity
		_play_anim("Jump", 0.08, 1.15)


func _unhandled_input(event: InputEvent) -> void:
	# Navigation souris : capture libre au clic gauche ou rotation au clic droit glissé + molette zoom
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_target_zoom = clampf(_target_zoom - 0.55, 2.8, 11.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_target_zoom = clampf(_target_zoom + 0.55, 2.8, 11.5)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			# Si on clique sur l'eau du lac, on crée une onde ; sinon on capture la souris pour tourner librement
			var world := get_parent()
			if world and world.has_method("try_touch_water") and world.try_touch_water(mb.position):
				return
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or _mouse_dragging:
			add_camera_delta(mm.relative, mouse_sensitivity)

	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and (ke.keycode == KEY_ESCAPE or ke.keycode == KEY_TAB):
			if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			elif ke.keycode == KEY_TAB:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
	if spring_arm:
		spring_arm.spring_length = lerpf(spring_arm.spring_length, _target_zoom, 10.0 * delta)

	if not is_on_floor():
		velocity.y -= gravity_scale * delta

	# Entrées clavier français AZERTY (ZQSD) / Flèches / QWERTY + joystick tactile
	var kb_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input_vec := touch_move_vec if touch_move_vec.length() > 0.06 else kb_input

	if Input.is_action_just_pressed("jump") and is_on_floor():
		request_jump()

	var cam_basis := Basis(Vector3.UP, _yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0

	var strength := clampf(input_vec.length(), 0.0, 1.0)
	var is_sprinting := Input.is_action_pressed("sprint") or (touch_move_vec.length() > 0.88)
	var target_speed := sprint_speed if is_sprinting else walk_speed

	if strength > 0.05:
		move_dir = move_dir.normalized()
		velocity.x = move_toward(velocity.x, move_dir.x * target_speed * strength, 30.0 * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * target_speed * strength, 30.0 * delta)

		var target_angle := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, turn_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 26.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 26.0 * delta)

	move_and_slide()

	# Limites douces du grand monde ouvert (560m x 560m -> rayon 262 m)
	var horiz := Vector2(global_position.x, global_position.z)
	if horiz.length() > _world_radius:
		var clamped := horiz.normalized() * _world_radius
		global_position.x = clamped.x
		global_position.z = clamped.y

	_update_skeletal_animation(Vector2(velocity.x, velocity.z).length(), is_sprinting)


func _update_skeletal_animation(horiz_speed: float, is_sprinting: bool) -> void:
	if not is_on_floor():
		_play_anim("Jump", 0.10, 1.0)
	elif horiz_speed > 6.4 or (is_sprinting and horiz_speed > 2.0):
		_play_anim("Run", 0.15, clampf(horiz_speed / 8.0, 0.85, 1.35))
	elif horiz_speed > 0.35:
		_play_anim("Walk", 0.16, clampf(horiz_speed / 4.8, 0.75, 1.30))
	else:
		_play_anim("Idle", 0.22, 1.0)
