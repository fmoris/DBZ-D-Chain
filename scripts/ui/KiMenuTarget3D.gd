class_name KiMenuTarget3D
extends StaticBody3D

## Diana / Panel 3D interactivo para VR y PC.
## Se activa al recibir el impacto directo de un Ki Blast (ProceduralKiProjectile.gd).
## 100% OpenXR safe (SubViewport + QuadMesh 3D, sin CanvasLayer).

signal target_blasted(action_id: StringName, is_charged: bool)

var action_id: StringName = &""
var single_shot: bool = false
var _consumed: bool = false
var _hit_cooldown: float = 0.0
var _base_pos: Vector3 = Vector3.ZERO
var _float_phase: float = 0.0
var _float_time: float = 0.0

var _sub_viewport: SubViewport = null
var _mesh_instance: MeshInstance3D = null
var _material: StandardMaterial3D = null
var _collision_shape: CollisionShape3D = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _panel_style: StyleBoxFlat = null
var _accent_color: Color = Color(0.0, 0.92, 0.72, 1.0)
var _is_hovered: bool = false


func configure(
	p_action_id: StringName,
	title_text: String,
	subtitle_text: String = "",
	accent_color: Color = Color(0.0, 0.92, 0.72, 1.0),
	panel_size_m: Vector2 = Vector2(1.42, 0.46),
	portrait_path: String = "",
	p_single_shot: bool = false
) -> void:
	action_id = p_action_id
	_accent_color = accent_color
	single_shot = p_single_shot
	_consumed = false
	_hit_cooldown = 0.0
	_float_phase = float(abs(hash(String(p_action_id))) % 628) * 0.01

	_clear_children()

	var is_portrait_card: bool = not portrait_path.is_empty()
	var is_key_cap: bool = (not is_portrait_card) and panel_size_m.x <= 0.45 and subtitle_text.is_empty()
	var vp_size: Vector2i = Vector2i(220, 220) if is_key_cap else (Vector2i(520, 620) if is_portrait_card else Vector2i(820, 260))

	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "TargetViewport"
	_sub_viewport.size = vp_size
	_sub_viewport.transparent_bg = true
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_sub_viewport)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sub_viewport.add_child(root)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 14
	panel.offset_top = 14
	panel.offset_right = -14
	panel.offset_bottom = -14

	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.02, 0.05, 0.08, 0.90)
	_panel_style.border_color = accent_color
	_panel_style.set_border_width_all(6)
	_panel_style.set_corner_radius_all(22)
	_panel_style.shadow_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.35)
	_panel_style.shadow_size = 12
	panel.add_theme_stylebox_override("panel", _panel_style)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 24
	vbox.offset_top = 18
	vbox.offset_right = -24
	vbox.offset_bottom = -18
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	if is_portrait_card and ResourceLoader.exists(portrait_path):
		var tex: Texture2D = load(portrait_path) as Texture2D
		if tex:
			var tex_rect := TextureRect.new()
			tex_rect.texture = tex
			tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex_rect.custom_minimum_size = Vector2(300, 300)
			vbox.add_child(tex_rect)

	_title_label = Label.new()
	_title_label.text = title_text
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var title_settings := LabelSettings.new()
	title_settings.font_size = 96 if is_key_cap else (48 if is_portrait_card else 44)
	title_settings.font_color = Color(0.98, 0.99, 1.0, 1.0)
	title_settings.outline_size = 8
	title_settings.outline_color = Color(0.02, 0.04, 0.06, 0.95)
	_title_label.label_settings = title_settings
	vbox.add_child(_title_label)

	if not subtitle_text.is_empty():
		_subtitle_label = Label.new()
		_subtitle_label.text = subtitle_text
		_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var sub_settings := LabelSettings.new()
		sub_settings.font_size = 24 if not is_portrait_card else 22
		sub_settings.font_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.95).lerp(Color.WHITE, 0.35)
		sub_settings.outline_size = 4
		sub_settings.outline_color = Color(0.01, 0.02, 0.03, 0.9)
		_subtitle_label.label_settings = sub_settings
		vbox.add_child(_subtitle_label)

	var quad := QuadMesh.new()
	quad.size = panel_size_m

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_texture = _sub_viewport.get_texture()

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "TargetQuad"
	_mesh_instance.mesh = quad
	_mesh_instance.material_override = _material
	add_child(_mesh_instance)

	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "TargetCollision"
	var box := BoxShape3D.new()
	box.size = Vector3(panel_size_m.x * 1.15, panel_size_m.y * 1.25, 0.55)
	_collision_shape.shape = box
	add_child(_collision_shape)

	_base_pos = position


func set_anchor_position(pos: Vector3) -> void:
	position = pos
	_base_pos = pos


func update_texts(title_text: String, subtitle_text: String = "") -> void:
	if _title_label:
		_title_label.text = title_text
	if _subtitle_label and not subtitle_text.is_empty():
		_subtitle_label.text = subtitle_text
	if _sub_viewport:
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func reset_ready() -> void:
	_consumed = false
	_hit_cooldown = 0.0
	_is_hovered = false
	scale = Vector3.ONE
	if _material:
		_material.albedo_color = Color.WHITE


func set_hovered(hovered: bool) -> void:
	if _is_hovered == hovered or _consumed:
		return
	_is_hovered = hovered
	if _panel_style:
		_panel_style.border_color = Color(1.0, 0.92, 0.25, 1.0) if hovered else _accent_color
		_panel_style.set_border_width_all(9 if hovered else 6)
	if _sub_viewport:
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	scale = Vector3(1.06, 1.06, 1.06) if hovered else Vector3.ONE


func _process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown -= delta
	if not visible:
		return
	_float_time += delta
	position.y = _base_pos.y + sin(_float_time * 2.0 + _float_phase) * 0.025


## Llamado directamente por ProceduralKiProjectile al impactar el panel
func on_ki_blast_hit(_hit_pos: Vector3, is_charged: bool, _hit_dir: Vector3) -> void:
	if not visible or _consumed or _hit_cooldown > 0.0:
		return
	_hit_cooldown = 0.45
	if single_shot:
		_consumed = true

	var audio_mgr: Node = get_tree().root.get_node_or_null("AudioActionManager") if (is_inside_tree() and get_tree() and get_tree().root) else null
	if audio_mgr and audio_mgr.has_method("play_action_2d"):
		audio_mgr.call("play_action_2d", "ki_blast_hit")

	if is_inside_tree():
		var tw: Tween = create_tween()
		if tw:
			tw.set_parallel(true)
			tw.tween_property(self, "scale", Vector3(1.16, 1.16, 1.16), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if _material:
				_material.albedo_color = Color(1.6, 1.45, 0.85, 1.0)
				tw.tween_property(_material, "albedo_color", Color.WHITE, 0.28)
			tw.chain().tween_property(self, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_CUBIC)

	target_blasted.emit(action_id, is_charged)


func _clear_children() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
