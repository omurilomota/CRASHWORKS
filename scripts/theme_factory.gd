class_name ThemeFactory
extends RefCounted
## Shared palette, UI styles and low-poly primitive helpers.

const GRAPHITE: Color = Color("14171c")
const AMBER: Color = Color("ffb020")
const HAZARD: Color = Color("ff5a1f")
const CYAN: Color = Color("2ee6ff")
const BONE: Color = Color("f4ead8")
const STEEL: Color = Color("8b93a7")
const SUCCESS: Color = Color("3ddc7a")
const DANGER: Color = Color("ff2e4d")
const BLACK: Color = Color("101216")


static func make_theme(high_contrast: bool = false) -> Theme:
	var theme: Theme = Theme.new()
	var primary_text: Color = Color.WHITE if high_contrast else BONE
	var accent: Color = Color("ffff00") if high_contrast else AMBER
	theme.default_font_size = 20
	theme.set_color("font_color", "Label", primary_text)
	theme.set_color("font_color", "Button", primary_text)
	theme.set_color("font_hover_color", "Button", accent)
	theme.set_color("font_pressed_color", "Button", GRAPHITE)
	theme.set_color("font_disabled_color", "Button", STEEL)
	theme.set_stylebox("normal", "Button", button_style(GRAPHITE.lightened(0.08), STEEL))
	theme.set_stylebox("hover", "Button", button_style(GRAPHITE.lightened(0.16), accent))
	theme.set_stylebox("pressed", "Button", button_style(accent, accent))
	theme.set_stylebox("disabled", "Button", button_style(GRAPHITE, STEEL.darkened(0.35)))
	theme.set_stylebox("focus", "Button", button_style(Color(0, 0, 0, 0), Color.WHITE if high_contrast else CYAN))
	theme.set_stylebox("panel", "PanelContainer", panel_style(GRAPHITE.lightened(0.035), STEEL.darkened(0.25)))
	theme.set_stylebox("panel", "Panel", panel_style(GRAPHITE.lightened(0.035), STEEL.darkened(0.25)))
	theme.set_color("font_color", "CheckButton", BONE)
	theme.set_color("font_color", "OptionButton", BONE)
	theme.set_stylebox("normal", "OptionButton", button_style(GRAPHITE.lightened(0.08), STEEL))
	theme.set_stylebox("hover", "OptionButton", button_style(GRAPHITE.lightened(0.16), AMBER))
	theme.set_stylebox("pressed", "OptionButton", button_style(AMBER, AMBER))
	theme.set_color("font_color", "RichTextLabel", BONE)
	return theme


static func button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	return style


static func panel_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


static func label(text_value: String, font_size: int = 20, color: Color = BONE) -> Label:
	var result: Label = Label.new()
	result.text = text_value
	font_size = maxi(font_size, 18)
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	return result


static func accessible(control: Control) -> Control:
	control.focus_mode = Control.FOCUS_ALL
	var minimum: Vector2 = control.custom_minimum_size
	control.custom_minimum_size = Vector2(minimum.x, maxf(minimum.y, 44.0))
	return control


static func button(text_value: String, min_width: float = 110.0) -> Button:
	var result: Button = Button.new()
	result.text = text_value
	result.custom_minimum_size = Vector2(min_width, 44)
	# Keyboard/gamepad focus is part of the public control contract.
	result.focus_mode = Control.FOCUS_ALL
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	accessible(result)
	return result


static func panel(border_color: Color = STEEL) -> PanelContainer:
	var result: PanelContainer = PanelContainer.new()
	result.add_theme_stylebox_override("panel", panel_style(GRAPHITE.lightened(0.035), border_color))
	return result


static func material(color_value: Color, metallic: float = 0.15, emission: float = 0.0) -> StandardMaterial3D:
	var result: StandardMaterial3D = StandardMaterial3D.new()
	result.albedo_color = color_value
	result.roughness = 0.62
	result.metallic = metallic
	if emission > 0.0:
		result.emission_enabled = true
		result.emission = color_value
		result.emission_energy_multiplier = emission
	return result


static func unshaded_material(color_value: Color, emission: float = 1.0) -> StandardMaterial3D:
	var result: StandardMaterial3D = material(color_value, 0.0, emission)
	result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return result


static func box(parent: Node3D, node_name: String, size_value: Vector3, position_value: Vector3, mat: Material) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size_value
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = position_value
	parent.add_child(instance)
	return instance


static func cylinder(parent: Node3D, node_name: String, radius: float, height: float, position_value: Vector3, mat: Material) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = position_value
	parent.add_child(instance)
	return instance


static func sphere(parent: Node3D, node_name: String, radius: float, position_value: Vector3, mat: Material) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = node_name
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = position_value
	parent.add_child(instance)
	return instance


static func label_3d(parent: Node3D, text_value: String, position_value: Vector3, color_value: Color = CYAN) -> Label3D:
	var label_node: Label3D = Label3D.new()
	label_node.text = text_value
	label_node.font_size = 42
	label_node.pixel_size = 0.006
	label_node.modulate = color_value
	label_node.outline_size = 4
	label_node.outline_modulate = GRAPHITE
	label_node.position = position_value
	parent.add_child(label_node)
	return label_node



static func lock_joint(joint: Generic6DOFJoint3D) -> void:
	# Godot 4.8 Generic6DOFJoint3D axis API. Zero limits lock each axis.
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
	joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
	joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
	joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)


static func make_joint(parent: Node3D, body_a: PhysicsBody3D, body_b: PhysicsBody3D) -> Generic6DOFJoint3D:
	var joint: Generic6DOFJoint3D = Generic6DOFJoint3D.new()
	joint.name = "Joint_" + String(body_a.name) + "_" + String(body_b.name)
	parent.add_child(joint)
	joint.node_a = joint.get_path_to(body_a)
	joint.node_b = joint.get_path_to(body_b)
	lock_joint(joint)
	return joint
