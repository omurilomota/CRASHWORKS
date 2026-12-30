shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float snow_level : hint_range(0.0, 1.0) = 0.0;
uniform float wet_level : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.93, 0.95, 1.0);
// Ground detail: macro patches, mid grass clumps and fine grain so the
// vertex-coloured terrain stops reading as flat plastic.
uniform float detail : hint_range(0.0, 1.5) = 1.0;

varying vec3 v_albedo;
varying vec3 v_world;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1) * 0.28 + vnoise(p * 4.3) * 0.17;
}

void vertex() {
	v_albedo = COLOR.rgb;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world.xz;
	float macro = fbm(wp * 0.032);
	float mid = fbm(wp * 0.42);
	float fine = vnoise(wp * 5.5);
	float grain = vnoise(wp * 19.0);
	float d = detail * (1.0 - clamp(snow_level, 0.0, 1.0) * 0.75);
	float shade = 1.0 + d * ((macro - 0.5) * 0.34 + (mid - 0.5) * 0.20 + (fine - 0.5) * 0.12 + (grain - 0.5) * 0.06);
	vec3 base = v_albedo * shade;
	base *= mix(vec3(0.94, 0.99, 0.90), vec3(1.05, 1.0, 0.90), macro);
	float snow = clamp(snow_level, 0.0, 1.0) * 0.88;
	ALBEDO = mix(base, snow_color, snow);
	ROUGHNESS = mix(clamp(mix(0.96, 0.70, wet_level) + (fine - 0.5) * 0.12 * d, 0.55, 1.0), 0.84, clamp(snow_level, 0.0, 1.0));
	METALLIC = 0.0;
	// Cheap bump from the mid noise slope, so slopes catch the light.
	float e = 0.25;
	float hx = fbm((wp + vec2(e, 0.0)) * 0.42) - mid;
	float hz = fbm((wp + vec2(0.0, e)) * 0.42) - mid;
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	wn = normalize(wn + vec3(hx, 0.0, hz) * 1.6 * d);
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
}
