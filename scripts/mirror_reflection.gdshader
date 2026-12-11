shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D reflection_tex : source_color, filter_linear;
uniform vec3 mirror_tint : source_color = vec3(0.95, 0.97, 0.96);
uniform float reflection_brightness : hint_range(0.5, 2.0) = 1.08;
uniform float edge_vignette : hint_range(0.0, 1.0) = 0.24;
uniform float dust_amount : hint_range(0.0, 0.5) = 0.065;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// Flip horizontal UV so the right-handed virtual mirror camera maps seamlessly to a true planar reflection.
	vec2 refl_uv = vec2(1.0 - UV.x, UV.y);
	vec3 refl = texture(reflection_tex, refl_uv).rgb;

	// Subtle antique mirror tarnish/vignette near frame borders
	vec2 centered = UV * 2.0 - 1.0;
	float edge = max(abs(centered.x), abs(centered.y));
	float vig = 1.0 - smoothstep(0.68, 1.02, edge) * edge_vignette;

	// Fine multi-scale antique glass dust & edge haze
	float n1 = value_noise(UV * vec2(14.0, 22.0));
	float n2 = value_noise(UV * vec2(38.0, 58.0));
	float n3 = value_noise(UV * vec2(96.0, 140.0));
	float smudge = n1 * 0.45 + n2 * 0.35 + n3 * 0.20;
	float grime_mask = smoothstep(0.42, 0.9, smudge) * dust_amount * (0.3 + 0.7 * edge);

	// Subtle cool glass Fresnel reflection edge
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0) * 0.06;

	vec3 col = refl * mirror_tint * reflection_brightness * vig;
	col = mix(col, vec3(0.07, 0.08, 0.085), grime_mask);
	col += vec3(0.08, 0.1, 0.11) * fresnel;

	ALBEDO = max(col, vec3(0.0));
}
