shader_type canvas_item;

uniform vec4 top_color : source_color = vec4(0.08, 0.03, 0.04, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.03, 0.015, 0.02, 1.0);
uniform vec4 ray_color : source_color = vec4(0.78, 0.06, 0.18, 1.0);
uniform float ray_strength : hint_range(0.0, 0.5) = 0.14;
uniform float halftone_strength : hint_range(0.0, 0.4) = 0.18;
uniform float smoke_strength : hint_range(0.0, 0.5) = 0.18;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = mix(top_color.rgb, bottom_color.rgb, uv.y);

	// Bottom crimson casino underglow + top-left gold & top-right magenta neon pools
	float glow_bot = smoothstep(0.68, 0.0, length((uv - vec2(0.5, 1.06)) * vec2(1.0, 1.45)));
	float glow_gold = smoothstep(0.58, 0.0, length((uv - vec2(0.08, 0.08)) * vec2(1.2, 1.3)));
	float glow_mag = smoothstep(0.55, 0.0, length((uv - vec2(0.92, 0.06)) * vec2(1.2, 1.3)));
	col += vec3(0.78, 0.06, 0.18) * glow_bot * 0.36;
	col += vec3(0.91, 0.72, 0.29) * glow_gold * 0.17;
	col += vec3(1.0, 0.16, 0.43) * glow_mag * 0.18;

	// Slow rotating manga sunburst rays
	vec2 centered = uv - vec2(0.5, 0.46);
	float angle = atan(centered.y, centered.x) + TIME * 0.07;
	float dist = length(centered);
	float rays = smoothstep(0.45, 0.65, sin(angle * 16.0));
	float ray_mask = smoothstep(0.75, 0.05, dist);
	col += ray_color.rgb * rays * ray_mask * ray_strength;

	// Subtle drifting casino smoke
	float s1 = noise(uv * vec2(3.2, 2.2) + vec2(TIME * 0.05, -TIME * 0.08));
	float s2 = noise(uv * vec2(6.5, 4.5) - vec2(TIME * 0.04, TIME * 0.06));
	float smoke = (s1 * 0.65 + s2 * 0.35) * smoothstep(0.2, 0.95, uv.y);
	col += vec3(0.55, 0.12, 0.18) * smoke * smoke_strength;

	// Manga halftone dots near edges
	vec2 cell = fract(FRAGCOORD.xy / 7.0) - vec2(0.5);
	float dot_mask = 1.0 - smoothstep(0.18, 0.30, length(cell));
	float edge_fade = smoothstep(0.25, 0.72, dist);
	col = mix(col, col + ray_color.rgb * 0.45, dot_mask * edge_fade * halftone_strength);

	COLOR = vec4(col, 1.0);
}
