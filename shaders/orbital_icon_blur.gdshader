shader_type canvas_item;

// Lightweight 2D depth-blur & dimming shader for Diegetic Orbital Battle Menu badges.
// Compatible with Godot 4.3 CanvasItem 2D lighting & post-processing (remains lit, preserves modulate).

uniform float blur_amount : hint_range(0.0, 5.0) = 0.0;
uniform float dim_factor : hint_range(0.0, 1.0) = 1.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 final_col;
	if (blur_amount <= 0.001) {
		final_col = texture(TEXTURE, UV);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * blur_amount;
		vec2 diag = px * 0.70710678;
		vec2 outer = px * 1.45;

		vec3 rgb_sum = vec3(0.0);
		float alpha_sum = 0.0;
		float weight_sum = 0.0;

		// Center tap
		vec4 c0 = texture(TEXTURE, clamp(UV, vec2(0.0), vec2(1.0)));
		rgb_sum += c0.rgb * c0.a * 4.0;
		alpha_sum += c0.a * 4.0;
		weight_sum += 4.0;

		// Inner cardinal taps (4)
		vec4 c1 = texture(TEXTURE, clamp(UV + vec2(px.x, 0.0), vec2(0.0), vec2(1.0)));
		vec4 c2 = texture(TEXTURE, clamp(UV + vec2(-px.x, 0.0), vec2(0.0), vec2(1.0)));
		vec4 c3 = texture(TEXTURE, clamp(UV + vec2(0.0, px.y), vec2(0.0), vec2(1.0)));
		vec4 c4 = texture(TEXTURE, clamp(UV + vec2(0.0, -px.y), vec2(0.0), vec2(1.0)));
		rgb_sum += (c1.rgb * c1.a + c2.rgb * c2.a + c3.rgb * c3.a + c4.rgb * c4.a) * 2.0;
		alpha_sum += (c1.a + c2.a + c3.a + c4.a) * 2.0;
		weight_sum += 8.0;

		// Inner diagonal taps (4)
		vec4 d1 = texture(TEXTURE, clamp(UV + vec2(diag.x, diag.y), vec2(0.0), vec2(1.0)));
		vec4 d2 = texture(TEXTURE, clamp(UV + vec2(-diag.x, diag.y), vec2(0.0), vec2(1.0)));
		vec4 d3 = texture(TEXTURE, clamp(UV + vec2(diag.x, -diag.y), vec2(0.0), vec2(1.0)));
		vec4 d4 = texture(TEXTURE, clamp(UV + vec2(-diag.x, -diag.y), vec2(0.0), vec2(1.0)));
		rgb_sum += (d1.rgb * d1.a + d2.rgb * d2.a + d3.rgb * d3.a + d4.rgb * d4.a) * 1.5;
		alpha_sum += (d1.a + d2.a + d3.a + d4.a) * 1.5;
		weight_sum += 6.0;

		// Outer cardinal taps (4) for softer depth falloff
		vec4 o1 = texture(TEXTURE, clamp(UV + vec2(outer.x, 0.0), vec2(0.0), vec2(1.0)));
		vec4 o2 = texture(TEXTURE, clamp(UV + vec2(-outer.x, 0.0), vec2(0.0), vec2(1.0)));
		vec4 o3 = texture(TEXTURE, clamp(UV + vec2(0.0, outer.y), vec2(0.0), vec2(1.0)));
		vec4 o4 = texture(TEXTURE, clamp(UV + vec2(0.0, -outer.y), vec2(0.0), vec2(1.0)));
		rgb_sum += (o1.rgb * o1.a + o2.rgb * o2.a + o3.rgb * o3.a + o4.rgb * o4.a) * 1.0;
		alpha_sum += (o1.a + o2.a + o3.a + o4.a) * 1.0;
		weight_sum += 4.0;

		vec3 avg_rgb = alpha_sum > 0.0001 ? (rgb_sum / alpha_sum) : vec3(0.0);
		float avg_a = alpha_sum / weight_sum;
		final_col = vec4(avg_rgb, avg_a);
	}

	final_col.rgb *= dim_factor;
	COLOR = final_col * v_modulate;
}
