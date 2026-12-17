extends CharacterBody3D
## Contrôleur 3e personne d'Outa : tactile Android (joystick + glisser caméra) et clavier/souris.

@export var walk_speed: float = 5.4
@export var sprint_speed: float = 8.4
@export var jump_velocity: float = 7.4
@export var gravity_scale: float = 20.0
@export var turn_speed: float = 10.0

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot

var touch_move_vec: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _pitch: float = -0.28
var _anim_time: float = 0.0

var _body_node: Node3D = null
var _arm_l: Node3D = null
var _arm_r: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _body_base_y: float = 0.0


func _ready() -> void:
	_load_outa_model()
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _load_outa_model() -> void:
	var scene_res = load("res://assets/models/outa_hero.glb")
	if scene_res and scene_res is PackedScene:
		var inst: Node3D = scene_res.instantiate()
		# En glTF Y-up, le visage d'Outa pointe déjà vers -Z (avant natif de Godot 4).
		visual_root.add_child(inst)
		_body_node = inst.find_child("Body", true, false) as Node3D
		_arm_l = inst.find_child("Arm_L", true, false) as Node3D
		_arm_r = inst.find_child("Arm_R", true, false) as Node3D
		_leg_l = inst.find_child("Leg_L", true, false) as Node3D
		_leg_r = inst.find_child("Leg_R", true, false) as Node3D
		if _body_node:
			_body_base_y = _body_node.position.y
	else:
		# Fallback propre si le GLB n'a pas encore été importé
		var fallback := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.38
		cap.height = 1.5
		fallback.mesh = cap
		fallback.position.y = 0.9
		visual_root.add_child(fallback)


func set_touch_move(vec: Vector2) -> void:
	touch_move_vec = vec


func add_camera_delta(delta: Vector2) -> void:
	_yaw -= delta.x * 0.0055
	_pitch = clamp(_pitch - delta.y * 0.0045, -1.05, 0.35)
	camera_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func request_jump() -> void:
	if is_on_floor():
		velocity.y = jump_velocity


func _physics_process(delta: float) -> void:
	# Gravité
	if not is_on_floor():
		velocity.y -= gravity_scale * delta

	# Entrées clavier + joystick tactile
	var kb_input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var input_vec := touch_move_vec if touch_move_vec.length() > 0.06 else kb_input

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Direction relative à l'orientation de la caméra
	var cam_basis := Basis(Vector3.UP, _yaw)
	var move_dir := (cam_basis * Vector3(input_vec.x, 0.0, input_vec.y))
	move_dir.y = 0.0

	var strength := clampf(input_vec.length(), 0.0, 1.0)
	var target_speed := walk_speed if strength < 0.85 else sprint_speed

	if strength > 0.05:
		move_dir = move_dir.normalized()
		velocity.x = move_toward(velocity.x, move_dir.x * target_speed * strength, 28.0 * delta)
		velocity.z = move_toward(velocity.z, move_dir.z * target_speed * strength, 28.0 * delta)

		var target_angle := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, turn_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)

	move_and_slide()

	# Limites douces du vaste monde (rayon 146 m : plaines, forêts denses, falaises & cascades)
	var horiz := Vector2(global_position.x, global_position.z)
	if horiz.length() > 146.0:
		var clamped := horiz.normalized() * 146.0
		global_position.x = clamped.x
		global_position.z = clamped.y

	_animate_outa(delta, Vector2(velocity.x, velocity.z).length())


func _animate_outa(delta: float, horiz_speed: float) -> void:
	if horiz_speed > 0.35:
		_anim_time += delta * (4.0 + horiz_speed * 1.15)
		var swing := sin(_anim_time) * clampf(horiz_speed / sprint_speed, 0.25, 1.0)
		var bounce := absf(cos(_anim_time)) * 0.08
		if _leg_l:
			_leg_l.rotation.x = swing * 0.65
		if _leg_r:
			_leg_r.rotation.x = -swing * 0.65
		if _arm_l:
			_arm_l.rotation.x = -swing * 0.55
		if _arm_r:
			_arm_r.rotation.x = swing * 0.35 - 0.22
		if _body_node:
			_body_node.position.y = _body_base_y + bounce
	else:
		_anim_time += delta * 2.1
		var breathe := sin(_anim_time) * 0.025
		if _leg_l:
			_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, 10.0 * delta)
		if _leg_r:
			_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, 10.0 * delta)
		if _arm_l:
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, 0.0, 10.0 * delta)
		if _arm_r:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.15, 10.0 * delta)
		if _body_node:
			_body_node.position.y = _body_base_y + breathe
