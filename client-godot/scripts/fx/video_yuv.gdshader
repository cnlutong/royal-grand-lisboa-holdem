shader_type canvas_item;
render_mode unshaded;
void fragment() {
	vec2 y_uv = UV * vec2(1.0,2.0/3.0);
	vec2 c_uv = y_uv * .5 + vec2(0.,2.0/3.0);
	// Clamp to each plane. Linear filtering must not sample a neighboring plane.
	c_uv = clamp(c_uv,vec2(0.,2./3.)+TEXTURE_PIXEL_SIZE*.5,vec2(.5,1.)-TEXTURE_PIXEL_SIZE*.5);
	float y = (texture(TEXTURE,y_uv).r - 16./255.) * (255./219.);
	float u = (texture(TEXTURE,c_uv).r - 128./255.) * (255./224.);
	float v = (texture(TEXTURE,c_uv+vec2(.5,0.)).r - 128./255.) * (255./224.);
	COLOR = vec4(clamp(vec3(y+1.402*v,y-.344136*u-.714136*v,y+1.772*u),vec3(0.),vec3(1.)),1.);
}
