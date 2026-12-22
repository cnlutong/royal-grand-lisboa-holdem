shader_type canvas_item;

uniform float impact_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_color : source_color = vec4(1.0, 0.82, 0.32, 1.0);

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv);
	float angle = atan(uv.y, uv.x);
	float rays = smoothstep(0.65, 0.98, abs(sin(angle * 26.0 + TIME * 12.0)));
	float vignette = smoothstep(0.22, 0.68, dist);
	float alpha = (rays * vignette * 0.55 + vignette * 0.35) * impact_amount;
	COLOR = vec4(tint_color.rgb, clamp(alpha, 0.0, 0.88));
}
