shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float snow_level : hint_range(0.0, 1.0) = 0.0;
uniform float wet_level : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.93, 0.95, 1.0);

varying vec3 v_albedo;

void vertex() {
	v_albedo = COLOR.rgb;
}

void fragment() {
	float snow = clamp(snow_level, 0.0, 1.0) * 0.88;
	ALBEDO = mix(v_albedo, snow_color, snow);
	ROUGHNESS = mix(mix(0.96, 0.70, wet_level), 0.84, clamp(snow_level, 0.0, 1.0));
	METALLIC = 0.0;
}
