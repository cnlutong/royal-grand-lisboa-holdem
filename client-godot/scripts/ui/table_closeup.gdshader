shader_type canvas_item;
render_mode unshaded;

// The shot extends from the dealer down to the first row of bets.
// Preserve both square action clips and widescreen highlights.
uniform vec3 framing = vec3(.5, .37, 1.0);
uniform float aspect = 1.777778;
uniform float height = 276.0;
uniform bool table_strip = false;
void fragment() {
	float y = UV.y * height;
	if (table_strip) {
		// 384 px insert plus matching matte. Keep the live room outside it.
		// New takes have extra felt below the wrists for an all-in spread.
		vec2 local = vec2((UV.x * 426.0 - 117.0) / 192.0, y * 2.0 * TEXTURE_PIXEL_SIZE.y);
		vec2 shot = clamp(local, vec2(.003), vec2(.997)) * vec2(.5, 1.);
		vec3 actor = texture(TEXTURE, shot).rgb;
		float mask = texture(TEXTURE, shot + vec2(.5, 0.)).r;
		COLOR = vec4(actor, COLOR.a * mask);
	} else {
		float side = abs(UV.x * 2.0 - 1.0);
		float flank = smoothstep(.34,.86,side);
		float bottom = height - 31.0 * flank;
		float mask = 1.0 - smoothstep(bottom - 61.0, bottom, y);
		// Same subject size and eye line for routine actions and highlights.
		vec2 shot_size = vec2(aspect, 1.0) * height * framing.z;
		vec2 offset = (UV - vec2(.5, .37)) * vec2(426.0, height);
		vec2 shot = framing.xy + offset / shot_size;
		vec3 rgb = texture(TEXTURE, clamp(shot, vec2(.002), vec2(.998))).rgb;
		vec2 edge = abs(shot - .5);
		float side_fade = 1.0 - smoothstep(.29, .50, edge.x + .22 * edge.y * edge.y);
		float end_fade = 1.0 - smoothstep(.395, .50, edge.y + .14 * edge.x * edge.x);
		rgb *= side_fade * end_fade;
		// Keep the room controls, player name and action readable over bright takes.
		float light = mix(.36,1.0,smoothstep(0.0,59.0,y));
		float vignette = mix(1.0,.38,smoothstep(.42,1.0,side));
		float shade = smoothstep(143.0,205.0,y) * flank;
		rgb *= light * vignette * (1.0 - .78*shade);
		COLOR = vec4(rgb, mask * COLOR.a);
	}
}
