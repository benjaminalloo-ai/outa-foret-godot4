extends Node3D
## Vaste Monde Ouvert Pixar + Poly Haven (320m x 320m) — Godot 4.8-stable Android :
## - 4 Biomes explorables : Clairière du Village, Grandes Plaines Fleuries, Forêts Denses, Cascades Émeraude
## - Modèles photogrammétriques CC0 Poly Haven + arbres botaniques à feuilles individuelles animées au vent
## - Falaises rocheuses + 2 grandes cascades animées avec écume, brume montante et lac interactif au toucher
## - Éclairage naturel Pixar (soleil, rebond ciel, rayons volumétriques, lucioles, lanternes des cabanes)

@export var dense_forest_trees: int = 310
@export var plains_grass_count: int = 165
@export var plains_flowers_count: int = 85
@export var forest_ferns_count: int = 95
@export var rock_count: int = 58
@export var mushroom_count: int = 44
@export var relic_count: int = 20

@onready var terrain_root: Node3D = $TerrainRoot
@onready var forest_props: Node3D = $ForestProps
@onready var atmosphere_root: Node3D = $AtmosphereRoot
@onready var player: CharacterBody3D = $Player
@onready var camera_3d: Camera3D = $Player/CameraPivot/SpringArm3D/Camera3D
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var sky_fill_light: DirectionalLight3D = $SkyFillLight
@onready var hud: CanvasLayer = $TouchHUD

const WORLD_SIZE: float = 560.0
const POND_CENTER := Vector2(22.0, -24.0)
const POND_RADIUS: float = 15.5
const POND_WATER_Y: float = -0.48
const CLIFF_CENTER := Vector2(36.0, -48.0)
const MAX_RIPPLES: int = 8

var _relics: Array[Node3D] = []
var _collected_relics: int = 0
var _elders: Array[Dictionary] = []
var _lilypads: Array[Dictionary] = []
var _sunbeams: Array[MeshInstance3D] = []
var _hut_lights: Array[OmniLight3D] = []
var _campfire_light: OmniLight3D = null
var _motes: Array[Dictionary] = []
var _mist_puffs: Array[Dictionary] = []
var _splash_drops: Array[Dictionary] = []

var _water_mat: ShaderMaterial = null
var _waterfall_mat: ShaderMaterial = null
var _beam_mat: ShaderMaterial = null
var _tree_wind_mats: Array[ShaderMaterial] = []
var _plant_wind_mats: Array[ShaderMaterial] = []
var _species_mat_cache: Dictionary = {}

var _ripples: Array[Vector4] = []
var _ripple_cursor: int = 0
var _foot_ripple_cd: float = 0.0
var _waterfall_ripple_cd: float = 0.0
var _current_biome: String = ""

var _time_index: int = 0
var _wind_index: int = 1
var _elapsed: float = 0.0

const TIME_MODES := [
	{
		"name": "Matin Doré",
		"sky": "res://assets/textures/sky_morning.hdr",
		"exposure": 1.04,
		"ambient_energy": 0.95,
		"sun_rot": Vector3(-34.0, 38.0, 0.0),
		"sun_color": Color(1.0, 0.94, 0.82),
		"sun_energy": 1.48,
		"fill_color": Color(0.58, 0.78, 1.0),
		"fill_energy": 0.28,
		"fog_color": Color(0.64, 0.76, 0.84),
		"fog_density": 0.0026,
		"water_sky": Color(0.54, 0.74, 0.88),
		"beam_color": Color(1.0, 0.93, 0.72),
		"beam_intensity": 0.13,
		"hut_light": 1.6,
	},
	{
		"name": "Crépuscule",
		"sky": "res://assets/textures/sky_dusk.hdr",
		"exposure": 0.95,
		"ambient_energy": 0.62,
		"sun_rot": Vector3(-14.0, 128.0, 0.0),
		"sun_color": Color(1.0, 0.56, 0.28),
		"sun_energy": 1.15,
		"fill_color": Color(0.38, 0.48, 0.82),
		"fill_energy": 0.16,
		"fog_color": Color(0.58, 0.38, 0.36),
		"fog_density": 0.0040,
		"water_sky": Color(0.76, 0.48, 0.36),
		"beam_color": Color(1.0, 0.62, 0.32),
		"beam_intensity": 0.16,
		"hut_light": 3.4,
	},
	{
		"name": "Nuit Lucioles",
		"sky": "res://assets/textures/sky_night.hdr",
		"exposure": 1.05,
		"ambient_energy": 0.55,
		"sun_rot": Vector3(-48.0, -42.0, 0.0),
		"sun_color": Color(0.48, 0.66, 1.0),
		"sun_energy": 0.42,
		"fill_color": Color(0.16, 0.28, 0.55),
		"fill_energy": 0.14,
		"fog_color": Color(0.07, 0.12, 0.22),
		"fog_density": 0.0052,
		"water_sky": Color(0.18, 0.30, 0.52),
		"beam_color": Color(0.45, 0.68, 1.0),
		"beam_intensity": 0.06,
		"hut_light": 5.2,
	},
]

const WIND_MODES := [
	{"name": "Vent Doux", "tree_str": 0.11, "tree_spd": 1.15, "plant_str": 0.11, "plant_spd": 1.45},
	{"name": "Brise Forêt", "tree_str": 0.24, "tree_spd": 1.75, "plant_str": 0.25, "plant_spd": 2.25},
	{"name": "Grand Vent", "tree_str": 0.46, "tree_spd": 2.60, "plant_str": 0.44, "plant_spd": 3.35},
]


func _ready() -> void:
	for _i in range(MAX_RIPPLES):
		_ripples.append(Vector4(0.0, 0.0, -10.0, 0.0))

	_build_vast_terrain()
	_build_lake_and_waterfalls()
	_populate_biomes()
	_spawn_tribe_elders()
	_spawn_relics()
	_build_sunbeams_and_motes()

	# Place Outa au cœur du village, avec vue directe vers le lac, les cascades et les plaines
	player.global_position = Vector3(0.0, get_terrain_height(0.0, 5.0) + 0.5, 5.0)

	hud.setup(self, player, relic_count)
	_apply_time_mode(0)
	_apply_wind_mode(1)
	_update_biome_hud()


# ---------------------------------------------------------------------------
# RELIEF MULTI-BIOMES (320m x 320m) : Plaines, Forêts, Vallée, Falaises +18m
# ---------------------------------------------------------------------------
func get_terrain_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var d_center := p.length()
	var clearing := smoothstep(8.0, 22.0, d_center)

	# 1. Plaines ouvertes ondulantes au Sud (z > 18) : collines très douces
	var plains_mask := smoothstep(14.0, 38.0, z) * smoothstep(55.0, 15.0, absf(x + 12.0))
	var rolling := sin(x * 0.036) * cos(z * 0.032) * 3.4 + cos(x * 0.018 - z * 0.022) * 2.4
	var detail := sin((x + z) * 0.095) * 0.55
	var base_h := (rolling + detail) * mix_f(1.0, 0.35, plains_mask) * clearing

	# 2. Massif rocheux & plateau de falaises pour les cascades au Nord-Est
	var d_cliff := p.distance_to(CLIFF_CENTER)
	var cliff_plateau := (1.0 - smoothstep(12.0, 30.0, d_cliff)) * 16.5
	var side_ridge := (1.0 - smoothstep(14.0, 34.0, p.distance_to(Vector2(50.0, -34.0)))) * 12.5
	var ridge_h := maxf(cliff_plateau, side_ridge)

	# 3. Bordures montagneuses lointaines douces autour du grand monde (560m x 560m)
	var edge_rim := smoothstep(218.0, 276.0, d_center) * 22.0

	# 4. Bassin profond du lac émeraude au pied des cascades
	var d_pond := p.distance_to(POND_CENTER)
	var pond_dip := (1.0 - smoothstep(POND_RADIUS * 0.55, POND_RADIUS + 4.5, d_pond)) * 2.4

	# Aplanit légèrement l'accès devant les cascades
	var h := base_h + ridge_h + edge_rim - pond_dip
	if d_pond < POND_RADIUS + 2.0:
		h = minf(h, POND_WATER_Y + smoothstep(POND_RADIUS - 2.0, POND_RADIUS + 2.0, d_pond) * 1.4 - 1.2)
	return h


func mix_f(a: float, b: float, t: float) -> float:
	return a + (b - a) * clampf(t, 0.0, 1.0)


func is_in_plains(x: float, z: float) -> bool:
	return z > 20.0 and x > -120.0 and x < 110.0


func get_biome_name(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	if p.distance_to(POND_CENTER) < POND_RADIUS + 14.0 or p.distance_to(CLIFF_CENTER) < 28.0:
		return "Cascades Émeraude"
	if p.length() < 18.5:
		return "Clairière du Village"
	if is_in_plains(pos.x, pos.z):
		return "Grandes Plaines Fleuries"
	return "Forêt Dense Ancienne"


func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _build_vast_terrain() -> void:
	var grid: int = 168
	var half: float = WORLD_SIZE * 0.5
	var step: float = WORLD_SIZE / float(grid)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for iz in range(grid):
		for ix in range(grid):
			var x0: float = -half + float(ix) * step
			var z0: float = -half + float(iz) * step
			var x1: float = x0 + step
			var z1: float = z0 + step

			var pts: Array[Vector3] = [
				Vector3(x0, get_terrain_height(x0, z0), z0),
				Vector3(x1, get_terrain_height(x1, z0), z0),
				Vector3(x1, get_terrain_height(x1, z1), z1),
				Vector3(x0, get_terrain_height(x0, z1), z1),
			]
			var cols: Array[Color] = []
			for pt in pts:
				var p2 := Vector2(pt.x, pt.z)
				var d_center := p2.length()
				var d_pond := p2.distance_to(POND_CENTER)
				# Sentiers reliant village -> lac/cascades, village -> plaines, village -> forêt ouest
				var path_lake := _dist_to_segment(p2, Vector2(0.0, 2.0), POND_CENTER + Vector2(-7.0, 7.0))
				var path_plains := _dist_to_segment(p2, Vector2(0.0, 4.0), Vector2(-6.0, 68.0))
				var path_forest := _dist_to_segment(p2, Vector2(-4.0, 0.0), Vector2(-62.0, -14.0))
				var d_path := minf(path_lake, minf(path_plains, path_forest))
				var w_path := maxf(1.0 - smoothstep(4.5, 11.0, d_center), 1.0 - smoothstep(1.8, 4.8, d_path))
				var w_wet := 1.0 - smoothstep(POND_RADIUS - 1.2, POND_RADIUS + 3.2, d_pond)
				cols.append(Color(clampf(w_path * 0.82, 0.0, 1.0), 1.0, clampf(w_wet, 0.0, 1.0), 1.0))

			# Triangle 1
			st.set_color(cols[0]); st.set_uv(Vector2(x0, z0) * 0.12); st.add_vertex(pts[0])
			st.set_color(cols[1]); st.set_uv(Vector2(x1, z0) * 0.12); st.add_vertex(pts[1])
			st.set_color(cols[2]); st.set_uv(Vector2(x1, z1) * 0.12); st.add_vertex(pts[2])
			# Triangle 2
			st.set_color(cols[0]); st.set_uv(Vector2(x0, z0) * 0.12); st.add_vertex(pts[0])
			st.set_color(cols[2]); st.set_uv(Vector2(x1, z1) * 0.12); st.add_vertex(pts[2])
			st.set_color(cols[3]); st.set_uv(Vector2(x0, z1) * 0.12); st.add_vertex(pts[3])

	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()

	var t_mat := ShaderMaterial.new()
	t_mat.shader = load("res://shaders/pixar_terrain.gdshader")
	t_mat.set_shader_parameter("grass_albedo", load("res://assets/textures/ph_ground_diff.jpg"))
	t_mat.set_shader_parameter("grass_normal", load("res://assets/textures/ph_ground_norm.jpg"))
	t_mat.set_shader_parameter("grass_roughness", load("res://assets/textures/ph_ground_rough.jpg"))
	t_mat.set_shader_parameter("path_albedo", load("res://assets/textures/ph_path_diff.jpg"))
	t_mat.set_shader_parameter("path_normal", load("res://assets/textures/ph_path_norm.jpg"))
	t_mat.set_shader_parameter("path_roughness", load("res://assets/textures/ph_path_rough.jpg"))
	t_mat.set_shader_parameter("cliff_albedo", load("res://assets/textures/ph_cliff_diff.jpg"))
	t_mat.set_shader_parameter("cliff_normal", load("res://assets/textures/ph_cliff_norm.jpg"))
	t_mat.set_shader_parameter("cliff_roughness", load("res://assets/textures/ph_cliff_rough.jpg"))
	t_mat.set_shader_parameter("pebble_albedo", load("res://assets/textures/ph_pebbles_diff.jpg"))
	t_mat.set_shader_parameter("pebble_normal", load("res://assets/textures/ph_pebbles_norm.jpg"))
	t_mat.set_shader_parameter("pebble_roughness", load("res://assets/textures/ph_pebbles_rough.jpg"))
	mesh.surface_set_material(0, t_mat)

	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	body.add_child(col)
	terrain_root.add_child(body)


# ---------------------------------------------------------------------------
# GRAND LAC ÉMERAUDE INTERACTIF + FALAISES FORESTIÈRES PHOTOGRAMMÉTRIQUES + CASCADES !
# ---------------------------------------------------------------------------
func _build_lake_and_waterfalls() -> void:
	# 1. Surface d'eau haute précision (72x72 subdivisions) avec réfraction, profondeur & ondes !
	var pond := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(POND_RADIUS * 2.15, POND_RADIUS * 2.15)
	plane.subdivide_width = 72
	plane.subdivide_depth = 72
	pond.mesh = plane
	pond.position = Vector3(POND_CENTER.x, POND_WATER_Y, POND_CENTER.y)
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/pixar_water.gdshader")
	_water_mat.set_shader_parameter("pond_center", POND_CENTER)
	_water_mat.set_shader_parameter("pond_radius", POND_RADIUS)
	_water_mat.set_shader_parameter("ripples", _ripples)
	pond.material_override = _water_mat
	terrain_root.add_child(pond)

	# 2. Parois rocheuses forestières photogrammétriques (Poly Haven rock_face_01 & 02) couvrant toute la falaise
	var cliff1_scene: PackedScene = load("res://assets/models/ph_cliff_face_01.glb")
	var cliff2_scene: PackedScene = load("res://assets/models/ph_cliff_face_02.glb")
	var ledge_rock_scene: PackedScene = load("res://assets/models/ph_moss_rock.glb")
	var cliff_specs: Array[Dictionary] = [
		{"scene": cliff1_scene, "pos": Vector3(26.5, -1.2, -39.5), "rot": 0.35, "sc": Vector3(1.25, 1.32, 1.15)},
		{"scene": cliff2_scene, "pos": Vector3(36.0, -1.2, -35.0), "rot": -0.38, "sc": Vector3(1.30, 1.30, 1.18)},
		{"scene": cliff1_scene, "pos": Vector3(44.5, -1.6, -27.5), "rot": -0.95, "sc": Vector3(1.22, 1.28, 1.15)},
		{"scene": cliff2_scene, "pos": Vector3(47.5, -1.8, -19.0), "rot": -1.42, "sc": Vector3(1.18, 1.24, 1.12)},
		{"scene": cliff2_scene, "pos": Vector3(15.8, -1.8, -39.5), "rot": 0.88, "sc": Vector3(1.05, 1.05, 1.00)},
		{"scene": cliff2_scene, "pos": Vector3(31.5, 5.5, -39.0),  "rot": 0.08, "sc": Vector3(1.15, 0.85, 1.05)},
		{"scene": cliff1_scene, "pos": Vector3(40.5, 4.8, -31.0),  "rot": -0.65, "sc": Vector3(1.18, 0.90, 1.08)},
	]
	for cs in cliff_specs:
		var c_sc: PackedScene = cs["scene"]
		if c_sc:
			var cl: Node3D = c_sc.instantiate()
			cl.position = cs["pos"]
			cl.rotation.y = cs["rot"]
			cl.scale = cs["sc"]
			forest_props.add_child(cl)

	# Rochers moussus encadrant le sommet et la base des deux cascades (cachent la naissance de la chute)
	if ledge_rock_scene:
		var wf_rocks: Array[Dictionary] = [
			{"pos": Vector3(24.6, 10.6, -36.0), "rot": 0.4, "sc": Vector3(1.8, 1.4, 1.6)},
			{"pos": Vector3(31.2, 10.5, -35.8), "rot": 1.7, "sc": Vector3(1.9, 1.5, 1.7)},
			{"pos": Vector3(33.0, 8.2, -31.5),  "rot": 2.4, "sc": Vector3(1.6, 1.3, 1.5)},
			{"pos": Vector3(37.2, 8.4, -30.8),  "rot": 0.9, "sc": Vector3(1.7, 1.4, 1.6)},
			{"pos": Vector3(22.6, POND_WATER_Y - 0.3, -31.0), "rot": 0.6, "sc": Vector3(1.6, 1.2, 1.5)},
			{"pos": Vector3(29.2, POND_WATER_Y - 0.3, -29.8), "rot": 2.1, "sc": Vector3(1.5, 1.1, 1.4)},
		]
		for wr in wf_rocks:
			var rk: Node3D = ledge_rock_scene.instantiate()
			rk.position = wr["pos"]
			rk.rotation.y = wr["rot"]
			rk.scale = wr["sc"]
			forest_props.add_child(rk)

	# 3. Deux grandes CASCADES réalistes multi-couches
	_waterfall_mat = ShaderMaterial.new()
	_waterfall_mat.shader = load("res://shaders/pixar_waterfall.gdshader")

	_add_waterfall_curtain(Vector3(28.0, 11.4, -36.5), Vector3(26.0, POND_WATER_Y - 0.15, -31.8), 5.6)
	_add_waterfall_curtain(Vector3(34.6, 8.9, -31.8),  Vector3(31.8, POND_WATER_Y - 0.15, -28.0), 3.6)

	# 4. Vrais nuages de brume & embruns GPUParticles3D au pied des cascades !
	var mist_tex: Texture2D = load("res://assets/textures/vfx_soft_mist.png")
	var mist_spots: Array[Vector3] = [
		Vector3(26.0, POND_WATER_Y + 0.4, -31.2),
		Vector3(31.8, POND_WATER_Y + 0.4, -27.5),
	]
	for sp in mist_spots:
		var gp := GPUParticles3D.new()
		gp.position = sp
		gp.amount = 42
		gp.lifetime = 3.4
		gp.preprocess = 2.5
		gp.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(16, 12, 16))

		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(3.0, 0.5, 1.6)
		pm.direction = Vector3(0.0, 1.0, 0.35)
		pm.spread = 35.0
		pm.initial_velocity_min = 0.7
		pm.initial_velocity_max = 1.8
		pm.gravity = Vector3(0.0, 0.16, 0.0)
		pm.scale_min = 2.8
		pm.scale_max = 5.4
		pm.color = Color(0.90, 0.96, 0.98, 0.36)
		gp.process_material = pm

		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		var qmat := StandardMaterial3D.new()
		qmat.albedo_texture = mist_tex
		qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		qmat.vertex_color_use_as_albedo = true
		qmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		quad.material = qmat
		gp.draw_pass_1 = quad
		atmosphere_root.add_child(gp)

	# 5. 10 Nénuphars flottant sur le lac
	var lily_scene: PackedScene = load("res://assets/models/pixar_lilypad.glb")
	if lily_scene:
		var offsets: Array[Vector2] = [
			Vector2(-6.8, 4.2), Vector2(-3.2, -6.5), Vector2(5.6, 5.2),
			Vector2(6.8, -1.5), Vector2(-8.4, -2.2), Vector2(1.4, 8.2),
			Vector2(-1.8, 7.6), Vector2(-9.5, 3.8), Vector2(3.5, 7.2), Vector2(-5.2, -8.0),
		]
		for i in range(offsets.size()):
			var lp: Node3D = lily_scene.instantiate()
			var wp: Vector2 = POND_CENTER + offsets[i]
			var sc: float = 0.82 + float(i % 3) * 0.18
			lp.position = Vector3(wp.x, POND_WATER_Y + 0.03, wp.y)
			lp.rotation.y = float(i) * 1.15
			lp.scale = Vector3.ONE * sc
			forest_props.add_child(lp)
			_lilypads.append({"node": lp, "xz": wp, "phase": float(i) * 1.37})


func _add_waterfall_curtain(top_pos: Vector3, bottom_pos: Vector3, width: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var horiz := Vector3(bottom_pos.x - top_pos.x, 0.0, bottom_pos.z - top_pos.z).normalized()
	var side := horiz.cross(Vector3.UP).normalized()
	var cols: int = 10
	var rows: int = 16

	for r in range(rows):
		var v0: float = float(r) / float(rows)
		var v1: float = float(r + 1) / float(rows)
		for c in range(cols):
			var u0: float = float(c) / float(cols)
			var u1: float = float(c + 1) / float(cols)

			var p00 := _wf_point(top_pos, bottom_pos, side, width, u0, v0)
			var p10 := _wf_point(top_pos, bottom_pos, side, width, u1, v0)
			var p11 := _wf_point(top_pos, bottom_pos, side, width, u1, v1)
			var p01 := _wf_point(top_pos, bottom_pos, side, width, u0, v1)

			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)

			st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
			st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
			st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)

	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _waterfall_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_root.add_child(mi)


func _wf_point(top_p: Vector3, bot_p: Vector3, side: Vector3, width: float, u: float, v: float) -> Vector3:
	# Courbe parabolique naturelle de chute d'eau (avance vite au sommet puis plonge verticalement)
	var horiz_t := pow(v, 0.55)
	var vert_t := pow(v, 1.55)
	var base := Vector3(
		lerpf(top_p.x, bot_p.x, horiz_t),
		lerpf(top_p.y, bot_p.y, vert_t),
		lerpf(top_p.z, bot_p.z, horiz_t)
	)
	var w_scale := 0.85 + 0.35 * v
	return base + side * ((u - 0.5) * width * w_scale)


# ---------------------------------------------------------------------------
# SHADER VENT FEUILLE PAR FEUILLE (partagé par espèce pour 60 FPS sur Android)
# ---------------------------------------------------------------------------
func _upgrade_foliage_wind(node: Node, species_key: String, target_prefix: String, is_plant: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if target_prefix.is_empty() or mi.name.begins_with(target_prefix):
			var mat: ShaderMaterial = _get_or_create_wind_mat(species_key, mi, is_plant)
			if mat:
				mi.material_override = mat
	for child in node.get_children():
		_upgrade_foliage_wind(child, species_key, target_prefix, is_plant)


func _get_or_create_wind_mat(species_key: String, mi: MeshInstance3D, is_plant: bool) -> ShaderMaterial:
	if _species_mat_cache.has(species_key):
		return _species_mat_cache[species_key] as ShaderMaterial

	var src_mat: Material = mi.get_active_material(0)
	var albedo_tex: Texture2D = null
	var normal_tex: Texture2D = null
	var alpha_cut: float = 0.0
	if src_mat is StandardMaterial3D:
		var sm := src_mat as StandardMaterial3D
		albedo_tex = sm.albedo_texture
		normal_tex = sm.normal_texture
		if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			alpha_cut = 0.42
	if albedo_tex == null:
		albedo_tex = load("res://assets/textures/ph_leaf_atlas_rgba.png")
		alpha_cut = 0.42

	var sh_mat := ShaderMaterial.new()
	sh_mat.shader = load("res://shaders/pixar_leaf_wind.gdshader")
	sh_mat.set_shader_parameter("albedo_tex", albedo_tex)
	if normal_tex != null:
		sh_mat.set_shader_parameter("normal_tex", normal_tex)
		sh_mat.set_shader_parameter("has_normal_tex", true)
	sh_mat.set_shader_parameter("alpha_scissor", alpha_cut)
	sh_mat.set_shader_parameter("enable_player_push", is_plant)
	if is_plant:
		sh_mat.set_shader_parameter("backlight_color", Color(0.62, 0.86, 0.28))
		_plant_wind_mats.append(sh_mat)
	else:
		sh_mat.set_shader_parameter("backlight_color", Color(0.55, 0.80, 0.22))
		_tree_wind_mats.append(sh_mat)

	_species_mat_cache[species_key] = sh_mat
	return sh_mat


# ---------------------------------------------------------------------------
# PEUPLEMENT DES 4 BIOMES : Village, Forêts Denses, Plaines Fleuries, Roches
# ---------------------------------------------------------------------------
func _populate_biomes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42198

	var tree_scenes: Array[Dictionary] = [
		{"key": "deciduous", "scene": load("res://assets/models/ph_tree_deciduous.glb")},
		{"key": "canopy",    "scene": load("res://assets/models/ph_tree_canopy.glb")},
		{"key": "fir",       "scene": load("res://assets/models/ph_tree_fir.glb")},
		{"key": "pine",      "scene": load("res://assets/models/ph_tree_pine.glb")},
	]
	var hut_scene: PackedScene = load("res://assets/models/pixar_hut.glb")
	var fern_scene: PackedScene = load("res://assets/models/ph_fern.glb")
	var grass_scene: PackedScene = load("res://assets/models/ph_grass.glb")
	var grass2_scene: PackedScene = load("res://assets/models/ph_grass_02.glb")
	var dandelion_scene: PackedScene = load("res://assets/models/ph_dandelion.glb")
	var shrub_scene: PackedScene = load("res://assets/models/ph_shrub.glb")
	var shrub1_scene: PackedScene = load("res://assets/models/ph_shrub_01.glb")
	var boulder_scene: PackedScene = load("res://assets/models/ph_boulder.glb")
	var moss_rock_scene: PackedScene = load("res://assets/models/ph_moss_rock.glb")
	var moss_rock2_scene: PackedScene = load("res://assets/models/ph_moss_rock_02.glb")
	var log_scene: PackedScene = load("res://assets/models/ph_fallen_log.glb")
	var stump_scene: PackedScene = load("res://assets/models/ph_stump.glb")
	var fire_pit_scene: PackedScene = load("res://assets/models/ph_fire_pit.glb")
	var mush_scene: PackedScene = load("res://assets/models/pixar_mushroom.glb")

	# 1. Village d'Outa : 2 cabanes en bois & pierre moussue + foyer de camp + troncs/souches
	if hut_scene:
		var huts: Array[Dictionary] = [
			{"pos": Vector2(-9.5, -6.5), "rot": 0.65, "sc": 1.05},
			{"pos": Vector2(-12.5, 6.2), "rot": 1.85, "sc": 0.94},
		]
		for h in huts:
			var hp: Vector2 = h["pos"]
			var hy := get_terrain_height(hp.x, hp.y)
			var hut: Node3D = hut_scene.instantiate()
			hut.position = Vector3(hp.x, hy - 0.18, hp.y)
			hut.rotation.y = h["rot"]
			hut.scale = Vector3.ONE * float(h["sc"])
			forest_props.add_child(hut)

			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 2.65 * float(h["sc"])
			cyl.height = 4.2 * float(h["sc"])
			cs.shape = cyl
			cs.position.y = 2.1 * float(h["sc"])
			sb.add_child(cs)
			hut.add_child(sb)

			var lamp := OmniLight3D.new()
			lamp.position = Vector3(0.0, 2.3, 2.8)
			lamp.light_color = Color(1.0, 0.72, 0.32)
			lamp.light_energy = 1.6
			lamp.omni_range = 13.0
			lamp.omni_attenuation = 1.6
			hut.add_child(lamp)
			_hut_lights.append(lamp)

	# Foyer de camp photogrammétrique Poly Haven + lumière vacillante + braises GPUParticles3D !
	if fire_pit_scene:
		var fp: Node3D = fire_pit_scene.instantiate()
		var fpos := Vector2(-4.8, 1.8)
		var fy := get_terrain_height(fpos.x, fpos.y)
		fp.position = Vector3(fpos.x, fy - 0.06, fpos.y)
		fp.scale = Vector3.ONE * 1.15
		forest_props.add_child(fp)

		_campfire_light = OmniLight3D.new()
		_campfire_light.position = Vector3(fpos.x, fy + 0.9, fpos.y)
		_campfire_light.light_color = Color(1.0, 0.56, 0.20)
		_campfire_light.light_energy = 2.4
		_campfire_light.omni_range = 14.0
		_campfire_light.omni_attenuation = 1.7
		atmosphere_root.add_child(_campfire_light)

		var embers := GPUParticles3D.new()
		embers.position = Vector3(fpos.x, fy + 0.35, fpos.y)
		embers.amount = 24
		embers.lifetime = 2.4
		embers.preprocess = 1.5
		var epm := ParticleProcessMaterial.new()
		epm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		epm.emission_sphere_radius = 0.45
		epm.direction = Vector3(0.0, 1.0, 0.0)
		epm.spread = 22.0
		epm.initial_velocity_min = 0.7
		epm.initial_velocity_max = 1.6
		epm.gravity = Vector3(0.15, 0.3, 0.05)
		epm.scale_min = 0.08
		epm.scale_max = 0.18
		epm.color = Color(1.0, 0.62, 0.18, 0.95)
		embers.process_material = epm
		var eq := QuadMesh.new()
		eq.size = Vector2(1.0, 1.0)
		var emat := StandardMaterial3D.new()
		emat.albedo_texture = load("res://assets/textures/vfx_spark_glow.png")
		emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		emat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		emat.vertex_color_use_as_albedo = true
		emat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		eq.material = emat
		embers.draw_pass_1 = eq
		atmosphere_root.add_child(embers)

	if log_scene:
		var log_spots: Array[Vector2] = [Vector2(-6.5, 11.0), Vector2(-34.0, -18.0), Vector2(44.0, 8.0), Vector2(-24.0, -48.0)]
		for lp in log_spots:
			var lg: Node3D = log_scene.instantiate()
			lg.position = Vector3(lp.x, get_terrain_height(lp.x, lp.y) - 0.42, lp.y)
			lg.rotation.y = rng.randf_range(0.0, TAU)
			lg.scale = Vector3.ONE * rng.randf_range(0.95, 1.40)
			forest_props.add_child(lg)

	if stump_scene:
		var stump_spots: Array[Vector2] = [
			Vector2(6.5, 4.5), Vector2(-14.5, -2.0), Vector2(14.0, -8.5),
			Vector2(-19.0, 14.0), Vector2(28.0, 14.0), Vector2(-28.0, -30.0),
		]
		for sp in stump_spots:
			var stp: Node3D = stump_scene.instantiate()
			stp.position = Vector3(sp.x, get_terrain_height(sp.x, sp.y) - 0.12, sp.y)
			stp.rotation.y = rng.randf_range(0.0, TAU)
			stp.scale = Vector3.ONE * rng.randf_range(0.85, 1.30)
			forest_props.add_child(stp)

	# 2. FORÊTS DENSES (arbres à feuilles individuelles & conifères) + bosquets isolés en plaine
	var placed_trees: int = 0
	var attempts: int = 0
	while placed_trees < dense_forest_trees and attempts < dense_forest_trees * 5:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(16.0, 235.0)
		var x := cos(angle) * dist
		var z := sin(angle) * dist

		# Préserve la clairière du village, les cabanes, le lac et la paroi des cascades
		if Vector2(x, z).length() < 16.5:
			continue
		if Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 3.2:
			continue
		if Vector2(x - CLIFF_CENTER.x, z - CLIFF_CENTER.y).length() < 15.0:
			continue
		# Garde les Grandes Plaines ouvertes (seulement 6 % de bosquets d'arbres isolés)
		if is_in_plains(x, z) and rng.randf() > 0.06:
			continue

		var pick_idx: int
		if z < -18.0 or x > 38.0:
			# Nord & Est : majorité de sapins/pins majestueux + feuillus
			pick_idx = 2 if rng.randf() < 0.35 else (3 if rng.randf() < 0.55 else rng.randi_range(0, 1))
		else:
			# Ouest & lisière des plaines : majorité d'arbres feuillus lumineux
			pick_idx = 0 if rng.randf() < 0.42 else (1 if rng.randf() < 0.72 else rng.randi_range(2, 3))

		var entry: Dictionary = tree_scenes[pick_idx]
		var t_scene: PackedScene = entry["scene"]
		if t_scene == null:
			continue

		var tree: Node3D = t_scene.instantiate()
		var sc := rng.randf_range(0.85, 1.38)
		tree.position = Vector3(x, get_terrain_height(x, z) - 0.18, z)
		tree.rotation.y = rng.randf_range(0.0, TAU)
		tree.scale = Vector3.ONE * sc
		forest_props.add_child(tree)
		_upgrade_foliage_wind(tree, "tree_" + String(entry["key"]), "Leaves_", false)

		# Collider tronc léger pour marcher dans la forêt dense sans traverser les troncs
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.48 * sc
		cyl.height = 4.6 * sc
		cs.shape = cyl
		cs.position.y = 2.2 * sc
		sb.add_child(cs)
		tree.add_child(sb)
		placed_trees += 1

	# 3. GRANDES PLAINES FLEURIES : herbes botaniques, pissenlits dorés & buissons animés au vent !
	if grass_scene:
		for i in range(plains_grass_count):
			var x: float
			var z: float
			if i < int(plains_grass_count * 0.72):
				# Concentré dans les plaines ouvertes au Sud
				x = rng.randf_range(-68.0, 48.0)
				z = rng.randf_range(16.0, 118.0)
			else:
				var a := rng.randf_range(0.0, TAU)
				var d := rng.randf_range(7.0, 75.0)
				x = cos(a) * d
				z = sin(a) * d
			if Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 0.8:
				continue
			var g: Node3D = grass_scene.instantiate()
			var sc := rng.randf_range(0.95, 1.75)
			g.position = Vector3(x, get_terrain_height(x, z) - 0.04, z)
			g.rotation.y = rng.randf_range(0.0, TAU)
			g.scale = Vector3.ONE * sc
			forest_props.add_child(g)
			_upgrade_foliage_wind(g, "plant_grass", "Plant_", true)

	if dandelion_scene and shrub_scene:
		for i in range(plains_flowers_count):
			var x := rng.randf_range(-64.0, 46.0)
			var z := rng.randf_range(18.0, 110.0)
			if Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 1.5:
				continue
			var is_flower := rng.randf() < 0.68
			var p_scene: PackedScene = dandelion_scene if is_flower else (shrub1_scene if (i % 2 == 0 and shrub1_scene != null) else shrub_scene)
			var p_node: Node3D = p_scene.instantiate()
			var sc := rng.randf_range(0.95, 1.55) if is_flower else rng.randf_range(0.85, 1.45)
			p_node.position = Vector3(x, get_terrain_height(x, z) - 0.04, z)
			p_node.rotation.y = rng.randf_range(0.0, TAU)
			p_node.scale = Vector3.ONE * sc
			forest_props.add_child(p_node)
			var skey := "plant_flower" if is_flower else ("plant_shrub1" if p_scene == shrub1_scene else "plant_shrub")
			_upgrade_foliage_wind(p_node, skey, "Plant_", true)

	# Buissons forestiers Poly Haven autour de la clairière & du lac
	if shrub1_scene:
		for i in range(28):
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(8.5, 42.0)
			var x := cos(a) * d
			var z := sin(a) * d
			if Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 1.2:
				continue
			if Vector2(x, z).distance_to(Vector2(0.0, 5.0)) < 5.5:
				continue
			var sh: Node3D = shrub1_scene.instantiate()
			var sc := rng.randf_range(0.78, 1.38)
			sh.position = Vector3(x, get_terrain_height(x, z) - 0.08, z)
			sh.rotation.y = rng.randf_range(0.0, TAU)
			sh.scale = Vector3.ONE * sc
			forest_props.add_child(sh)
			_upgrade_foliage_wind(sh, "plant_shrub1", "Plant_", true)

	# 4. SOUS-BOIS DENSE : Fougères botaniques Poly Haven
	if fern_scene:
		for i in range(forest_ferns_count):
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(7.0, 96.0)
			var x := cos(a) * d
			var z := sin(a) * d
			if is_in_plains(x, z) or Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 0.5:
				continue
			var fn: Node3D = fern_scene.instantiate()
			var sc := rng.randf_range(0.85, 1.65)
			fn.position = Vector3(x, get_terrain_height(x, z) - 0.06, z)
			fn.rotation.y = rng.randf_range(0.0, TAU)
			fn.scale = Vector3.ONE * sc
			forest_props.add_child(fn)
			_upgrade_foliage_wind(fn, "plant_fern", "Plant_", true)

	# 5. ROCHERS PHOTOGRAMMÉTRIQUES (moussus & galets autour du lac, cascades et forêts)
	var rock_pool: Array[PackedScene] = []
	if moss_rock_scene: rock_pool.append(moss_rock_scene)
	if moss_rock2_scene: rock_pool.append(moss_rock2_scene)
	if boulder_scene: rock_pool.append(boulder_scene)
	for i in range(rock_count + 16):
		if rock_pool.is_empty():
			break
		var r_scene: PackedScene = rock_pool[i % rock_pool.size()]
		var x: float
		var z: float
		if i < 20:
			var a := (TAU / 20.0) * float(i) + rng.randf_range(-0.16, 0.16)
			var rad := POND_RADIUS + rng.randf_range(-0.4, 3.0)
			x = POND_CENTER.x + cos(a) * rad
			z = POND_CENTER.y + sin(a) * rad
		else:
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(14.0, 118.0)
			x = cos(a) * d
			z = sin(a) * d
		var rk: Node3D = r_scene.instantiate()
		var sc := rng.randf_range(0.65, 1.55)
		rk.position = Vector3(x, get_terrain_height(x, z) - 0.36, z)
		rk.rotation.y = rng.randf_range(0.0, TAU)
		rk.scale = Vector3(sc, sc * rng.randf_range(0.70, 1.15), sc)
		forest_props.add_child(rk)

	# 6. Champignons forestiers dans les sous-bois et près de l'eau
	if mush_scene:
		for i in range(mushroom_count):
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(8.0, 88.0)
			var x := cos(a) * d
			var z := sin(a) * d
			if is_in_plains(x, z) or Vector2(x - POND_CENTER.x, z - POND_CENTER.y).length() < POND_RADIUS + 0.8:
				continue
			var m: Node3D = mush_scene.instantiate()
			var sc := rng.randf_range(0.55, 1.05)
			m.position = Vector3(x, get_terrain_height(x, z) - 0.04, z)
			m.rotation.y = rng.randf_range(0.0, TAU)
			m.scale = Vector3.ONE * sc
			forest_props.add_child(m)

	# 7. Tapis d'herbe dense GPU MultiMeshInstance3D (900 touffes Poly Haven en 1 draw call !)
	if grass2_scene:
		_spawn_multimesh_grass(grass2_scene, rng)


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for c in node.get_children():
		var found := _find_first_mesh_instance(c)
		if found:
			return found
	return null


func _spawn_multimesh_grass(grass_scene: PackedScene, rng: RandomNumberGenerator) -> void:
	var tmp: Node3D = grass_scene.instantiate()
	var mi := _find_first_mesh_instance(tmp)
	if mi == null or mi.mesh == null:
		tmp.queue_free()
		return
	var gmesh: Mesh = mi.mesh
	var gmat := _get_or_create_wind_mat("plant_grass2_mm", mi, true)
	tmp.queue_free()

	var transforms: Array[Transform3D] = []
	for i in range(1600):
		var x: float
		var z: float
		if i < 480:
			# Autour de la clairière, des sentiers et des berges du lac
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(3.8, 38.0)
			x = cos(a) * d
			z = sin(a) * d
		elif i < 1150:
			# Vastes Grandes Plaines Fleuries
			x = rng.randf_range(-110.0, 95.0)
			z = rng.randf_range(14.0, 175.0)
		else:
			# Sous-bois de la forêt dense
			var a := rng.randf_range(0.0, TAU)
			var d := rng.randf_range(18.0, 145.0)
			x = cos(a) * d
			z = sin(a) * d
		var p2 := Vector2(x, z)
		if p2.distance_to(POND_CENTER) < POND_RADIUS + 0.6:
			continue
		if p2.distance_to(Vector2(-4.8, 1.8)) < 2.2:
			continue
		var y := get_terrain_height(x, z)
		if y > 7.5:
			continue
		var sc := rng.randf_range(1.05, 1.92)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.35), sc))
		transforms.append(Transform3D(b, Vector3(x, y - 0.05, z)))

	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = gmesh
	mm.instance_count = transforms.size()
	for idx in range(transforms.size()):
		mm.set_instance_transform(idx, transforms[idx])

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = gmat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	forest_props.add_child(mmi)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found:
			return found
	return null


func _spawn_tribe_elders() -> void:
	var elder_scene: PackedScene = load("res://assets/models/tribe_elder.glb")
	if elder_scene == null:
		return

	var specs: Array[Dictionary] = [
		{
			"name": "Sage Kora",
			"pos": Vector2(-4.5, -2.5),
			"rot": 0.65,
			"msg": "Explore notre vaste monde de 560 m, Outa ! Au nord-est rugissent les Cascades Émeraude, au sud s'étendent les Plaines Fleuries, et à l'ouest la Forêt Dense.",
		},
		{
			"name": "Ancien Mylo",
			"pos": Vector2(10.5, -14.5),
			"rot": -0.85,
			"msg": "Approche du grand lac sous les cascades ! Clique ou touche l'eau pour créer des ondes et faire danser les nénuphars !",
		},
		{
			"name": "Gardienne Luma",
			"pos": Vector2(-6.0, 34.0),
			"rot": 2.95,
			"msg": "Ici commencent les Grandes Plaines Fleuries ! Maintiens Shift pour courir et utilise la molette de la souris pour ajuster la caméra.",
		},
	]

	for s in specs:
		var inst: Node3D = elder_scene.instantiate()
		var p2: Vector2 = s["pos"]
		inst.position = Vector3(p2.x, get_terrain_height(p2.x, p2.y), p2.y)
		inst.rotation.y = s["rot"]
		forest_props.add_child(inst)
		var ap := _find_anim_player(inst)
		if ap:
			for an in ap.get_animation_list():
				var a: Animation = ap.get_animation(an)
				if a:
					a.loop_mode = Animation.LOOP_LINEAR
			if ap.has_animation("Idle"):
				ap.play("Idle")
		_elders.append({"node": inst, "anim": ap, "name": s["name"], "msg": s["msg"]})


func _spawn_relics() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77712

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.42)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.84, 0.28)
	mat.emission_energy_multiplier = 2.8
	mat.roughness = 0.14

	for i in range(relic_count):
		var angle := (TAU / float(relic_count)) * float(i) + rng.randf_range(-0.18, 0.18)
		var dist := rng.randf_range(14.0, 92.0)
		var x := cos(angle) * dist
		var z := sin(angle) * dist
		var base_y := maxf(get_terrain_height(x, z), POND_WATER_Y) + 1.20

		var orb := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.32
		sph.height = 0.64
		orb.mesh = sph
		orb.material_override = mat
		orb.position = Vector3(x, base_y, z)
		orb.set_meta("base_y", base_y)
		orb.set_meta("phase", rng.randf_range(0.0, TAU))
		forest_props.add_child(orb)
		_relics.append(orb)


func _build_sunbeams_and_motes() -> void:
	_beam_mat = ShaderMaterial.new()
	_beam_mat.shader = load("res://shaders/sunbeam_shaft.gdshader")
	var beam_spots: Array[Vector3] = [
		Vector3(0.0, 8.2, 0.0),
		Vector3(21.0, 8.8, -22.0),
		Vector3(-28.0, 9.0, -14.0),
		Vector3(-8.0, 8.2, 38.0),
		Vector3(16.0, 8.4, 48.0),
		Vector3(-42.0, 9.2, 12.0),
	]
	for pos in beam_spots:
		var mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.4
		cyl.bottom_radius = 3.8
		cyl.height = 19.0
		cyl.radial_segments = 16
		cyl.cap_top = false
		cyl.cap_bottom = false
		mi.mesh = cyl
		mi.material_override = _beam_mat
		mi.position = pos
		mi.rotation_degrees = Vector3(24.0, 32.0, -14.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		atmosphere_root.add_child(mi)
		_sunbeams.append(mi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 9090
	var mote_mat := StandardMaterial3D.new()
	mote_mat.albedo_color = Color(1.0, 0.96, 0.62)
	mote_mat.emission_enabled = true
	mote_mat.emission = Color(1.0, 0.88, 0.36)
	mote_mat.emission_energy_multiplier = 3.2
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var sph := SphereMesh.new()
	sph.radius = 0.06
	sph.height = 0.12
	sph.radial_segments = 6
	sph.rings = 4

	for i in range(44):
		var m := MeshInstance3D.new()
		m.mesh = sph
		m.material_override = mote_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bx := rng.randf_range(-58.0, 58.0)
		var bz := rng.randf_range(-56.0, 62.0)
		var by := maxf(get_terrain_height(bx, bz), POND_WATER_Y) + rng.randf_range(0.9, 5.2)
		m.position = Vector3(bx, by, bz)
		atmosphere_root.add_child(m)
		_motes.append({"node": m, "base": Vector3(bx, by, bz), "phase": rng.randf_range(0.0, TAU), "spd": rng.randf_range(0.6, 1.4)})


# ---------------------------------------------------------------------------
# EAU INTERACTIVE AU TOUCHER + CHUTES DES CASCADES
# ---------------------------------------------------------------------------
func spawn_water_ripple(world_xz: Vector2, strength: float = 1.0, with_splash: bool = true) -> void:
	if world_xz.distance_to(POND_CENTER) > POND_RADIUS + 0.6:
		return
	_ripples[_ripple_cursor] = Vector4(world_xz.x, world_xz.y, _elapsed, clampf(strength, 0.2, 1.5))
	_ripple_cursor = (_ripple_cursor + 1) % MAX_RIPPLES
	if _water_mat:
		_water_mat.set_shader_parameter("ripples", _ripples)
	if with_splash:
		_spawn_splash_droplets(Vector3(world_xz.x, POND_WATER_Y + 0.04, world_xz.y), strength)


func try_touch_water(screen_pos: Vector2) -> bool:
	if camera_3d == null:
		return false
	var ray_origin := camera_3d.project_ray_origin(screen_pos)
	var ray_dir := camera_3d.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.001:
		return false
	var t := (POND_WATER_Y - ray_origin.y) / ray_dir.y
	if t <= 0.0 or t > 140.0:
		return false
	var hit := ray_origin + ray_dir * t
	var hit_xz := Vector2(hit.x, hit.z)
	if hit_xz.distance_to(POND_CENTER) <= POND_RADIUS:
		spawn_water_ripple(hit_xz, 1.35, true)
		return true
	return false


func _spawn_splash_droplets(origin: Vector3, strength: float) -> void:
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.88, 0.98, 1.0, 0.88)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.emission_enabled = true
	drop_mat.emission = Color(0.65, 0.90, 1.0)
	drop_mat.emission_energy_multiplier = 0.65
	drop_mat.roughness = 0.1

	var sph := SphereMesh.new()
	sph.radius = 0.055
	sph.height = 0.11
	sph.radial_segments = 6
	sph.rings = 4

	var count: int = 8
	for i in range(count):
		var ang := (TAU / float(count)) * float(i) + randf_range(-0.25, 0.25)
		var spd := randf_range(0.9, 1.9) * strength
		var d := MeshInstance3D.new()
		d.mesh = sph
		d.material_override = drop_mat
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.position = origin
		atmosphere_root.add_child(d)
		_splash_drops.append({
			"node": d,
			"vel": Vector3(cos(ang) * spd, randf_range(2.2, 3.8) * strength, sin(ang) * spd),
			"life": 0.65,
		})


func _update_biome_hud() -> void:
	var b := get_biome_name(player.global_position)
	if b != _current_biome:
		_current_biome = b
		hud.update_biome_label(b)


func _process(delta: float) -> void:
	_elapsed += delta
	_update_biome_hud()

	if _campfire_light:
		_campfire_light.light_energy = 2.2 + sin(_elapsed * 9.5) * 0.35 + cos(_elapsed * 15.2) * 0.22

	if _water_mat:
		_water_mat.set_shader_parameter("time_sec", _elapsed)

	var ppos := player.global_position
	for pm in _plant_wind_mats:
		pm.set_shader_parameter("player_world_pos", ppos)

	# Ondes régulières naturelles aux points d'impact des 2 cascades !
	_waterfall_ripple_cd -= delta
	if _waterfall_ripple_cd <= 0.0:
		var wf_spot := Vector2(26.0, -31.8) if (int(_elapsed) % 2 == 0) else Vector2(31.8, -28.0)
		spawn_water_ripple(wf_spot, 0.85, false)
		_waterfall_ripple_cd = 1.15

	# Ondes automatiques quand Outa marche dans le lac !
	_foot_ripple_cd = maxf(0.0, _foot_ripple_cd - delta)
	var player_xz := Vector2(ppos.x, ppos.z)
	if player_xz.distance_to(POND_CENTER) < POND_RADIUS and ppos.y < POND_WATER_Y + 0.55:
		var move_spd := Vector2(player.velocity.x, player.velocity.z).length()
		if move_spd > 0.65 and _foot_ripple_cd <= 0.0:
			spawn_water_ripple(player_xz, clampf(move_spd / 7.5, 0.50, 1.15), true)
			_foot_ripple_cd = 0.25

	# Animation de la brume qui monte au pied des cascades
	for mp in _mist_puffs:
		var mn: Node3D = mp["node"]
		var mb: Vector3 = mp["base"]
		var ph: float = mp["phase"]
		var cycle := fmod(_elapsed * 0.55 + ph, 1.0)
		mn.position = mb + Vector3(sin(_elapsed + ph) * 0.5, cycle * 2.2, cos(_elapsed * 0.8 + ph) * 0.5)
		var sc := 0.75 + sin(cycle * PI) * 0.85
		mn.scale = Vector3(sc, sc * 0.75, sc)

	# Nénuphars qui réagissent au vent et aux ondes
	for lp in _lilypads:
		var node: Node3D = lp["node"]
		var xz: Vector2 = lp["xz"]
		var ph: float = lp["phase"]
		var bob := sin(_elapsed * 1.9 + ph) * 0.032
		var tilt := cos(_elapsed * 1.5 + ph) * 0.05
		for rp in _ripples:
			if rp.w > 0.001:
				var age := _elapsed - rp.z
				if age >= 0.0 and age < 3.6:
					var d := xz.distance_to(Vector2(rp.x, rp.y))
					var wf := age * 3.1
					var band := exp(-pow((d - wf) * 1.35, 2.0))
					var fade := (1.0 - age / 3.6)
					var ring := sin((d - wf) * 7.8) * band * fade * fade * rp.w
					bob += ring * 0.14
					tilt += ring * 0.24
		node.position.y = POND_WATER_Y + 0.035 + bob
		node.rotation.x = tilt
		node.rotation.z = tilt * 0.7

	# Gouttelettes d'éclaboussures
	for i in range(_splash_drops.size() - 1, -1, -1):
		var sd := _splash_drops[i]
		var n: Node3D = sd["node"]
		var v: Vector3 = sd["vel"]
		v.y -= 11.5 * delta
		n.position += v * delta
		sd["vel"] = v
		sd["life"] -= delta
		var sc := clampf(float(sd["life"]) / 0.65, 0.05, 1.0)
		n.scale = Vector3.ONE * sc
		if float(sd["life"]) <= 0.0 or n.position.y < POND_WATER_Y - 0.1:
			n.queue_free()
			_splash_drops.remove_at(i)

	# Lucioles / poussières d'or flottantes
	for m in _motes:
		var mn: Node3D = m["node"]
		var base: Vector3 = m["base"]
		var ph: float = m["phase"]
		var sp: float = m["spd"]
		mn.position = base + Vector3(
			sin(_elapsed * sp * 0.8 + ph) * 0.85,
			sin(_elapsed * sp * 1.4 + ph * 1.7) * 0.45,
			cos(_elapsed * sp * 0.7 + ph) * 0.85
		)

	# Collecte des reliques lumineuses
	for i in range(_relics.size() - 1, -1, -1):
		var orb := _relics[i]
		if not is_instance_valid(orb):
			_relics.remove_at(i)
			continue
		var by: float = orb.get_meta("base_y")
		var ph: float = orb.get_meta("phase")
		orb.position.y = by + sin(_elapsed * 2.8 + ph) * 0.24
		orb.rotation.y += delta * 1.8
		if ppos.distance_to(orb.global_position) < 1.85:
			orb.queue_free()
			_relics.remove_at(i)
			_collected_relics += 1
			hud.update_relics(_collected_relics, relic_count)
			if _collected_relics >= relic_count:
				hud.show_dialogue("Tribu d'Outa", "Incroyable Outa ! Tu as exploré plaines, forêts et cascades et trouvé toutes les lucioles !")

	var near_elder := _get_nearest_elder(4.5)
	hud.set_interact_target(near_elder.get("name", "") if not near_elder.is_empty() else "")
	if Input.is_action_just_pressed("interact"):
		trigger_interact()


func _get_nearest_elder(max_dist: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for e in _elders:
		var node: Node3D = e["node"]
		var d := player.global_position.distance_to(node.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func trigger_interact() -> void:
	var elder := _get_nearest_elder(4.8)
	if not elder.is_empty():
		hud.show_dialogue(elder["name"], elder["msg"])
		var ap = elder.get("anim", null)
		if ap is AnimationPlayer and (ap as AnimationPlayer).has_animation("Talk"):
			(ap as AnimationPlayer).play("Talk", 0.2)


func cycle_time_mode() -> void:
	_time_index = (_time_index + 1) % TIME_MODES.size()
	_apply_time_mode(_time_index)


func cycle_wind_mode() -> void:
	_wind_index = (_wind_index + 1) % WIND_MODES.size()
	_apply_wind_mode(_wind_index)


func _apply_wind_mode(idx: int) -> void:
	var w: Dictionary = WIND_MODES[idx]
	for tm in _tree_wind_mats:
		tm.set_shader_parameter("wind_strength", w["tree_str"])
		tm.set_shader_parameter("wind_speed", w["tree_spd"])
	for pm in _plant_wind_mats:
		pm.set_shader_parameter("wind_strength", w["plant_str"])
		pm.set_shader_parameter("wind_speed", w["plant_spd"])
	hud.update_wind_label(w["name"])


func _apply_time_mode(idx: int) -> void:
	var cfg: Dictionary = TIME_MODES[idx]
	sun_light.rotation_degrees = cfg["sun_rot"]
	sun_light.light_color = cfg["sun_color"]
	sun_light.light_energy = cfg["sun_energy"]

	if sky_fill_light:
		sky_fill_light.light_color = cfg["fill_color"]
		sky_fill_light.light_energy = cfg["fill_energy"]

	var env := world_env.environment
	if env:
		env.fog_light_color = cfg["fog_color"]
		env.fog_density = cfg["fog_density"]
		env.tonemap_exposure = cfg["exposure"]
		env.ambient_light_energy = cfg["ambient_energy"]
		var sky_tex = load(cfg["sky"])
		if sky_tex and env.sky and env.sky.sky_material is PanoramaSkyMaterial:
			(env.sky.sky_material as PanoramaSkyMaterial).panorama = sky_tex

	if _water_mat:
		_water_mat.set_shader_parameter("sky_reflect_color", cfg["water_sky"])

	if _beam_mat:
		_beam_mat.set_shader_parameter("beam_color", cfg["beam_color"])
		_beam_mat.set_shader_parameter("intensity", cfg["beam_intensity"])

	for lamp in _hut_lights:
		lamp.light_energy = cfg["hut_light"]

	hud.update_time_label(cfg["name"])
