shader_type canvas_item;

uniform float speed : hint_range(0.1, 3.0) = 0.65;
uniform float width : hint_range(0.02, 0.3) = 0.09;
uniform vec4 glint_color : source_color = vec4(1.0, 0.97, 0.82, 0.85);

void fragment() {
	vec4 base = texture(TEXTURE, UV) * COLOR;
	float band = fract(TIME * speed * 0.35) * 2.4 - 0.7;
	float diag = UV.x + UV.y * 0.32;
	float shine = smoothstep(width, 0.0, abs(diag - band));
	vec3 rgb = mix(base.rgb, glint_color.rgb, shine * glint_color.a);
	COLOR = vec4(rgb, base.a);
}
