shader_type canvas_item;
render_mode unshaded;
uniform vec4 felt : source_color;
uniform bool original = true;
uniform float stage_height = 810.0;

uniform sampler2D room_frame : source_color, filter_linear, repeat_disable;
uniform sampler2D operation : source_color, filter_linear, repeat_disable;
uniform bool room_live = false;
uniform float operation_mix = 0.0;

void fragment() {
	float y = UV.y * stage_height;
	float sy = y;
	if (y > stage_height - 176.0) {
		sy = 578.0 + y - (stage_height - 176.0);
	} else if (y > 192.0) {
		sy = 192.0 + (y - 192.0) * 386.0 / (stage_height - 368.0);
	}
	vec2 uv = vec2(UV.x,sy/921.5);
	// The source includes character 0 at lower left. Reconstruct the empty
	// rail from the matching right side for spectators and other characters.
	if (sy > 575.0 && uv.x < .42) {
		uv.x = 1.0 - uv.x;
	}
	vec3 rgb = texture(TEXTURE,uv).rgb;
	// The upper 480 source rows keep their aspect ratio on every table height.
	if (sy < 211.0) {
		vec2 shot = vec2(UV.x,sy/240.0);
		float edge = 1.0-smoothstep(148.,162.,sy);
		if (room_live) rgb = mix(rgb,texture(room_frame,shot).rgb,edge);
		if (operation_mix > 0.0) {
			vec2 local = vec2(shot.x*2.0-.5,shot.y*1.125);
			float mask = 1.0-smoothstep(.35,.49,abs(local.x-.5));
			rgb = mix(rgb,texture(operation,local).rgb,mask*(1.0-smoothstep(198.,211.,sy))*operation_mix);
		}
	}
	// The green-channel excess isolates the felt, leaving faces, brass and
	// timber intact. Preserve the photographic variation across the cloth.
	if (!original && sy > 155.0) {
		float green = rgb.g - max(rgb.r,rgb.b);
		float mask = smoothstep(.001,.006,green);
		float light = clamp(rgb.g/.016, .24, 1.65);
		rgb = mix(rgb,felt.rgb*light*.25,mask);
	}
	COLOR = vec4(rgb,1.0);
}
