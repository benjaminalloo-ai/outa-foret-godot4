extends CanvasLayer
## Interface tactile Pixar pour tablette Android :
## - Joystick virtuel fluide (moitié gauche)
## - Caméra 360° au glisser (moitié droite) + TAP SUR L'EAU pour créer des ondes & éclaboussures !
## - Boutons Saut, Parler, Ambiance (Matin / Crépuscule / Nuit) et Vent (Doux / Brise / Grand Vent)

var _world: Node3D = null
var _player: CharacterBody3D = null

var _joy_touch_id: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_knob: Vector2 = Vector2.ZERO
var _joy_radius: float = 82.0

var _cam_touch_id: int = -1
var _cam_start_pos: Vector2 = Vector2.ZERO
var _cam_last_pos: Vector2 = Vector2.ZERO
var _cam_drag_dist: float = 0.0

var _joy_canvas: Control = null
var _relic_label: Label = null
var _biome_label: Label = null
var _time_btn: Button = null
var _wind_btn: Button = null
var _interact_btn: Button = null
var _dialogue_panel: PanelContainer = null
var _dialogue_title: Label = null
var _dialogue_body: Label = null
var _dialogue_timer: float = 0.0


func setup(world: Node3D, player: CharacterBody3D, total_relics: int) -> void:
	_world = world
	_player = player
	_build_ui(total_relics)


func _build_ui(total_relics: int) -> void:
	_joy_canvas = _JoystickDraw.new()
	_joy_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_joy_canvas)

	# Barre supérieure gauche : titre + biome actuel + compteur lucioles
	var top_bar := PanelContainer.new()
	top_bar.position = Vector2(20, 18)
	top_bar.add_theme_stylebox_override("panel", _glass_style(Color(0.08, 0.14, 0.11, 0.74), 18))
	add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	top_bar.add_child(hbox)

	var title := Label.new()
	title.text = "  Outa"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", Color(0.95, 0.98, 0.92))
	hbox.add_child(title)

	_biome_label = Label.new()
	_biome_label.text = "• Clairière du Village"
	_biome_label.add_theme_font_size_override("font_size", 19)
	_biome_label.add_theme_color_override("font_color", Color(0.66, 0.96, 0.78))
	hbox.add_child(_biome_label)

	_relic_label = Label.new()
	_relic_label.text = "• Lucioles : 0 / %d  " % total_relics
	_relic_label.add_theme_font_size_override("font_size", 19)
	_relic_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	hbox.add_child(_relic_label)

	# Bouton Ambiance (en haut à droite)
	_time_btn = _make_button("Matin Doré", Vector2(174, 46), Color(0.14, 0.22, 0.18, 0.78))
	_time_btn.anchor_left = 1.0
	_time_btn.anchor_right = 1.0
	_time_btn.offset_left = -194
	_time_btn.offset_right = -20
	_time_btn.offset_top = 18
	_time_btn.offset_bottom = 64
	_time_btn.pressed.connect(_on_time_pressed)
	add_child(_time_btn)

	# Bouton Vent (juste à gauche d'Ambiance)
	_wind_btn = _make_button("Brise Forêt", Vector2(158, 46), Color(0.12, 0.26, 0.30, 0.78))
	_wind_btn.anchor_left = 1.0
	_wind_btn.anchor_right = 1.0
	_wind_btn.offset_left = -364
	_wind_btn.offset_right = -206
	_wind_btn.offset_top = 18
	_wind_btn.offset_bottom = 64
	_wind_btn.pressed.connect(_on_wind_pressed)
	add_child(_wind_btn)

	# Bouton SAUT (en bas à droite)
	var jump_btn := _make_button("SAUT", Vector2(112, 112), Color(0.18, 0.56, 0.34, 0.82), 56)
	jump_btn.anchor_left = 1.0
	jump_btn.anchor_right = 1.0
	jump_btn.anchor_top = 1.0
	jump_btn.anchor_bottom = 1.0
	jump_btn.offset_left = -146
	jump_btn.offset_right = -34
	jump_btn.offset_top = -148
	jump_btn.offset_bottom = -36
	jump_btn.pressed.connect(_on_jump_pressed)
	add_child(jump_btn)

	# Bouton PARLER (près d'un membre de la tribu)
	_interact_btn = _make_button("PARLER", Vector2(138, 58), Color(0.86, 0.56, 0.16, 0.90), 26)
	_interact_btn.anchor_left = 1.0
	_interact_btn.anchor_right = 1.0
	_interact_btn.anchor_top = 1.0
	_interact_btn.anchor_bottom = 1.0
	_interact_btn.offset_left = -304
	_interact_btn.offset_right = -166
	_interact_btn.offset_top = -120
	_interact_btn.offset_bottom = -62
	_interact_btn.visible = false
	_interact_btn.pressed.connect(_on_interact_pressed)
	add_child(_interact_btn)

	# Boîte de dialogue en bas au centre
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.anchor_left = 0.5
	_dialogue_panel.anchor_right = 0.5
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.offset_left = -300
	_dialogue_panel.offset_right = 300
	_dialogue_panel.offset_top = -152
	_dialogue_panel.offset_bottom = -26
	_dialogue_panel.add_theme_stylebox_override("panel", _glass_style(Color(0.08, 0.12, 0.10, 0.88), 20))
	_dialogue_panel.visible = false
	add_child(_dialogue_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_dialogue_panel.add_child(vbox)

	_dialogue_title = Label.new()
	_dialogue_title.add_theme_font_size_override("font_size", 20)
	_dialogue_title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	vbox.add_child(_dialogue_title)

	_dialogue_body = Label.new()
	_dialogue_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_body.add_theme_font_size_override("font_size", 18)
	_dialogue_body.add_theme_color_override("font_color", Color(0.95, 0.96, 0.94))
	vbox.add_child(_dialogue_body)

	show_dialogue("Bienvenue dans la Forêt d'Outa", "Clavier AZERTY : Z Q S D (bouger), Shift (courir), Espace (sauter), E (parler), Souris (caméra & molette zoom, Échap pour libérer). Sur tablette : joystick gauche + glisser droite.", 8.0)


func _make_button(label: String, min_size: Vector2, bg: Color, radius: int = 16) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", _glass_style(bg, radius))
	btn.add_theme_stylebox_override("hover", _glass_style(bg.lightened(0.12), radius))
	btn.add_theme_stylebox_override("pressed", _glass_style(bg.darkened(0.15), radius))
	return btn


func _glass_style(bg: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(1.0, 1.0, 1.0, 0.26)
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _on_time_pressed() -> void:
	if _world:
		_world.cycle_time_mode()


func _on_wind_pressed() -> void:
	if _world:
		_world.cycle_wind_mode()


func _on_jump_pressed() -> void:
	if _player:
		_player.request_jump()


func _on_interact_pressed() -> void:
	if _world:
		_world.trigger_interact()


func update_relics(current: int, total: int) -> void:
	if _relic_label:
		_relic_label.text = "• Lucioles : %d / %d  " % [current, total]


func update_biome_label(biome_name: String) -> void:
	if _biome_label:
		_biome_label.text = "• " + biome_name


func update_time_label(mode_name: String) -> void:
	if _time_btn:
		_time_btn.text = mode_name


func update_wind_label(wind_name: String) -> void:
	if _wind_btn:
		_wind_btn.text = wind_name


func set_interact_target(target_name: String) -> void:
	if _interact_btn:
		_interact_btn.visible = not target_name.is_empty()
		if _interact_btn.visible:
			_interact_btn.text = "Parler : " + target_name.split(" ")[0]


func show_dialogue(speaker: String, text: String, duration: float = 6.5) -> void:
	if _dialogue_panel:
		_dialogue_title.text = speaker
		_dialogue_body.text = text
		_dialogue_panel.visible = true
		_dialogue_timer = duration


func _process(delta: float) -> void:
	if _dialogue_timer > 0.0:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0 and _dialogue_panel:
			_dialogue_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var half_x := vp_size.x * 0.45

	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			# Si l'utilisateur touche directement la surface de l'étang, on déclenche une onde immédiate !
			if _world and _world.try_touch_water(ev.position):
				return
			if ev.position.x < half_x and _joy_touch_id == -1:
				_joy_touch_id = ev.index
				_joy_origin = ev.position
				_joy_knob = ev.position
				_sync_joystick()
			elif ev.position.x >= half_x and _cam_touch_id == -1:
				_cam_touch_id = ev.index
				_cam_start_pos = ev.position
				_cam_last_pos = ev.position
				_cam_drag_dist = 0.0
		else:
			if ev.index == _joy_touch_id:
				_joy_touch_id = -1
				if _player:
					_player.set_touch_move(Vector2.ZERO)
				_sync_joystick()
			elif ev.index == _cam_touch_id:
				# Si tap rapide sans glisser, retente un toucher d'eau
				if _cam_drag_dist < 14.0 and _world:
					_world.try_touch_water(ev.position)
				_cam_touch_id = -1

	elif event is InputEventScreenDrag:
		var dg := event as InputEventScreenDrag
		if dg.index == _joy_touch_id:
			var offset := dg.position - _joy_origin
			if offset.length() > _joy_radius:
				offset = offset.normalized() * _joy_radius
			_joy_knob = _joy_origin + offset
			if _player:
				_player.set_touch_move(offset / _joy_radius)
			_sync_joystick()
		elif dg.index == _cam_touch_id:
			var delta := dg.position - _cam_last_pos
			_cam_drag_dist += delta.length()
			_cam_last_pos = dg.position
			if _player:
				_player.add_camera_delta(delta)


func _sync_joystick() -> void:
	if _joy_canvas:
		_joy_canvas.active = (_joy_touch_id != -1)
		_joy_canvas.origin = _joy_origin
		_joy_canvas.knob = _joy_knob
		_joy_canvas.radius = _joy_radius
		_joy_canvas.queue_redraw()


class _JoystickDraw extends Control:
	var active: bool = false
	var origin: Vector2 = Vector2.ZERO
	var knob: Vector2 = Vector2.ZERO
	var radius: float = 82.0

	func _draw() -> void:
		var vp := get_viewport_rect().size
		var center := origin if active else Vector2(126.0, vp.y - 126.0)
		var knob_pos := knob if active else center
		var base_alpha := 0.34 if active else 0.20

		draw_circle(center, radius, Color(1.0, 1.0, 1.0, base_alpha * 0.45))
		draw_arc(center, radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, base_alpha + 0.18), 3.0, true)
		draw_circle(knob_pos, 32.0, Color(0.92, 0.98, 0.88, 0.62 if active else 0.35))
