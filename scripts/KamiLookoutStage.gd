@tool
class_name KamiLookoutStage
extends Node3D

const KAMI_GLB_PATH: String = "res://assets/stages/kami_lookout/kami_lookout.glb"
const KAMI_COLLIDERS_PATH: String = "res://assets/stages/kami_lookout/kami_colliders.json"

@export var model_y_offset: float = 0.0
@export var platform_radius: float = 83.0
@export var floor_surface_y: float = 0.50
@export var floor_albedo_tint: Color = Color(0.56, 0.57, 0.55, 1.0)
@export var palace_albedo_tint: Color = Color(0.76, 0.77, 0.75, 1.0)

const ALPHA_CUTOUT_MATS: PackedStringArray = [
	"acdbMaterial122",
	"acdbMaterial124",
	"acdbMaterial125",
	"acdbMaterial134",
]
const SKY_CLOUD_ALPHA_MATS: PackedStringArray = [
	"acdbMaterial117",
	"acdbMaterial119",
	"acdbMaterial121",
]
const FLOOR_MAT_HINTS: PackedStringArray = [
	"acdbmaterial3",
	"yuka",
	"k_08_block",
]

var _glb_instance: Node3D = null


func _ready() -> void:
	_setup_stage()
	if not Engine.is_editor_hint():
		_setup_floor_collider()
		_setup_structure_colliders()


func _setup_stage() -> void:
	_glb_instance = get_node_or_null("KamiLookoutGLB") as Node3D
	if _glb_instance == null:
		var packed: PackedScene = load(KAMI_GLB_PATH) as PackedScene
		if packed == null:
			push_error("KamiLookoutStage: no se pudo cargar %s" % KAMI_GLB_PATH)
			return
		_glb_instance = packed.instantiate() as Node3D
		_glb_instance.name = "KamiLookoutGLB"
		add_child(_glb_instance)

	_glb_instance.position = Vector3(0.0, model_y_offset, 0.0)
	_configure_visual_materials(_glb_instance)


func _configure_visual_materials(root: Node) -> void:
	for child in root.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			var is_sky: bool = mi.name.findn("SkyDome") >= 0
			if is_sky:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var mesh_res: Mesh = mi.mesh
			if mesh_res != null:
				for surf_idx in range(mesh_res.get_surface_count()):
					var mat: Material = mi.get_active_material(surf_idx)
					if mat is BaseMaterial3D:
						var bm: BaseMaterial3D = mat.duplicate() as BaseMaterial3D
						var mname: String = bm.resource_name
						var mname_l: String = mname.to_lower()
						if is_sky:
							bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
							bm.cull_mode = BaseMaterial3D.CULL_DISABLED
							bm.disable_fog = true
							if _matches_any(mname, SKY_CLOUD_ALPHA_MATS):
								bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						else:
							bm.roughness = 0.98
							bm.metallic = 0.0
							bm.metallic_specular = 0.0
							if _is_alpha_cutout_material(mname, mname_l, bm):
								bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
								bm.alpha_scissor_threshold = 0.45
								bm.cull_mode = BaseMaterial3D.CULL_DISABLED
							elif _matches_any_lower(mname_l, FLOOR_MAT_HINTS):
								bm.roughness = 1.0
								bm.albedo_color = floor_albedo_tint
							else:
								bm.albedo_color = palace_albedo_tint
						mi.set_surface_override_material(surf_idx, bm)
		_configure_visual_materials(child)


func _is_alpha_cutout_material(mname: String, mname_l: String, bm: BaseMaterial3D) -> bool:
	if bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		return true
	if _matches_any(mname, ALPHA_CUTOUT_MATS):
		return true
	return mname_l.contains("alp") or mname_l.contains("leaf") or mname_l.contains("kusa") or mname_l.contains("line")


func _matches_any(value: String, patterns: PackedStringArray) -> bool:
	for p in patterns:
		if value == p or value.contains(p):
			return true
	return false


func _matches_any_lower(value_l: String, patterns: PackedStringArray) -> bool:
	for p in patterns:
		if value_l.contains(p):
			return true
	return false


func _setup_floor_collider() -> void:
	if get_node_or_null("KamiFloor_StaticBody") != null:
		return
	var body := StaticBody3D.new()
	body.name = "KamiFloor_StaticBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	col.name = "PlatformFloorShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = platform_radius
	cyl.height = 1.0
	col.shape = cyl
	col.position = Vector3(0.0, floor_surface_y - 0.5, 0.0)
	body.add_child(col)
	add_child(body)


func _setup_structure_colliders() -> void:
	if get_node_or_null("KamiStructures_StaticBody") != null:
		return
	if not FileAccess.file_exists(KAMI_COLLIDERS_PATH):
		push_warning("KamiLookoutStage: no se encontró %s" % KAMI_COLLIDERS_PATH)
		return

	var raw_text: String = FileAccess.get_file_as_string(KAMI_COLLIDERS_PATH)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary) or not parsed.has("colliders"):
		push_warning("KamiLookoutStage: JSON inválido en %s" % KAMI_COLLIDERS_PATH)
		return

	var body := StaticBody3D.new()
	body.name = "KamiStructures_StaticBody"
	body.collision_layer = 1
	body.collision_mask = 0

	var entries: Array = parsed["colliders"]
	var added_count: int = 0
	for item in entries:
		if not (item is Dictionary):
			continue
		var ctype: String = str(item.get("type", ""))
		var pos_arr: Array = item.get("pos", [0.0, 0.0, 0.0])
		if pos_arr.size() < 3:
			continue
		var col := CollisionShape3D.new()
		col.name = str(item.get("name", "Collider_%d" % added_count))
		col.position = Vector3(float(pos_arr[0]), float(pos_arr[1]) + model_y_offset, float(pos_arr[2]))

		if ctype == "cylinder":
			var cyl := CylinderShape3D.new()
			cyl.radius = float(item.get("radius", 0.5))
			cyl.height = float(item.get("height", 10.0))
			col.shape = cyl
			body.add_child(col)
			added_count += 1
		elif ctype == "box":
			var sz_arr: Array = item.get("size", [1.0, 1.0, 1.0])
			if sz_arr.size() >= 3:
				var box := BoxShape3D.new()
				box.size = Vector3(float(sz_arr[0]), float(sz_arr[1]), float(sz_arr[2]))
				col.shape = box
				body.add_child(col)
				added_count += 1

	add_child(body)
	print("[KamiLookoutStage] Colisionadores físicos cargados: %d primitivas (Templo + árboles)." % added_count)
