@tool
class_name DriveColorGrade
extends CanvasLayer
## Full-screen color grade drawn on layer 0 so it sits over the 3D view and
## behind the HUD (UI CanvasLayer is layer 1 by default).

const SHADER_PATH: String = "res://scripts/world/color_grade.gdshader"

var rect: ColorRect
var material: ShaderMaterial


func _ready() -> void:
	layer = 0
	var shader: Shader = load(SHADER_PATH) as Shader
	material = ShaderMaterial.new()
	material.shader = shader
	rect = ColorRect.new()
	rect.name = "GradeRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.material = material
	add_child(rect)


func set_params(contrast: float, saturation: float, vignette: float, lift: Color, gain: Color) -> void:
	if material == null:
		return
	material.set_shader_parameter("contrast", contrast)
	material.set_shader_parameter("saturation", saturation)
	material.set_shader_parameter("vignette", vignette)
	material.set_shader_parameter("lift_color", lift)
	material.set_shader_parameter("gain_color", gain)
