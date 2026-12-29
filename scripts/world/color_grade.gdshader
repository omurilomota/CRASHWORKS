shader_type canvas_item;
render_mode unshaded;

// Lightweight screen grade applied after the 3D pass and before the HUD:
// subtle color curve (lift/gain), contrast, saturation and a soft vignette.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear, repeat_disable;
uniform float contrast : hint_range(0.5, 1.5) = 1.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_start : hint_range(0.0, 1.0) = 0.42;
uniform vec3 lift_color : source_color = vec3(0.0);
uniform vec3 gain_color : source_color = vec3(1.0);

void fragment() {
	vec3 color = texture(screen_texture, SCREEN_UV).rgb;
	color = color * gain_color + lift_color * (1.0 - color);
	color = (color - 0.5) * contrast + 0.5;
	float luma = dot(max(color, vec3(0.0)), vec3(0.2126, 0.7152, 0.0722));
	color = mix(vec3(luma), color, saturation);
	vec2 centered = SCREEN_UV - vec2(0.5);
	float dist = length(centered) * 1.41421356;
	float shade = smoothstep(vignette_start, 1.0, dist);
	color *= 1.0 - shade * vignette;
	COLOR = vec4(clamp(color, vec3(0.0), vec3(1.0)), 1.0);
}
