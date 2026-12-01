shader_type canvas_item;

// Lightweight CRT post-process overlay shader with barrel curvature, rounded bezel corners,
// scanlines, vignette, subtle radial RGB aberration, and brightness compensation.
// Uses filter_linear so curved UV distortion interpolates smoothly without tearing pixels.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float curvature : hint_range(0.0, 0.25) = 0.012;
uniform float corner_radius : hint_range(0.0, 0.2) = 0.025;
uniform float corner_softness : hint_range(0.001, 0.05) = 0.012;
uniform float scanline_opacity : hint_range(0.0, 0.6) = 0.12;
uniform float scanline_count : hint_range(90.0, 540.0) = 270.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.20;
uniform float aberration_amount : hint_range(0.0, 0.01) = 0.0022;
uniform float brightness_boost : hint_range(0.8, 1.4) = 1.08;

void fragment() {
	vec2 centered = SCREEN_UV * 2.0 - 1.0;
	vec2 offset = centered.yx * centered.yx;
	vec2 warped_centered = centered + centered * offset * curvature;
	vec2 warped_uv = warped_centered * 0.5 + 0.5;

	// Aspect-corrected rounded-box SDF in height-normalized [-1, 1] tube space.
	// Using [0, corner_softness] transition keeps flat screens (0% curvature/radius) unbordered.
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 0.00001);
	vec2 tube_pos = vec2(warped_centered.x * aspect, warped_centered.y);
	vec2 tube_half_size = vec2(aspect, 1.0);
	vec2 q = abs(tube_pos) - (tube_half_size - vec2(corner_radius));
	float corner_dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner_radius;
	float bezel_mask = 1.0 - smoothstep(0.0, corner_softness, corner_dist);

	// Subtle radial RGB separation (zero at screen center, increasing toward edges)
	vec2 ab_offset = warped_centered * aberration_amount;
	float r = texture(screen_texture, clamp(warped_uv + ab_offset, vec2(0.0), vec2(1.0))).r;
	float g = texture(screen_texture, clamp(warped_uv, vec2(0.0), vec2(1.0))).g;
	float b = texture(screen_texture, clamp(warped_uv - ab_offset, vec2(0.0), vec2(1.0))).b;
	vec3 col = vec3(r, g, b);

	// Pixel-center-aligned curved scanlines (phase 0.5 + 0.5*cos peaks brightness at pixel centers)
	float scanline_dark = 0.5 + 0.5 * cos(warped_uv.y * scanline_count * 6.28318530718);
	float scanline_factor = 1.0 - scanline_opacity * scanline_dark;

	// Smooth edge vignette in warped tube UV space
	vec2 vig_uv = warped_uv * (1.0 - warped_uv.yx);
	float vig_raw = clamp(16.0 * vig_uv.x * vig_uv.y, 0.0, 1.0);
	float vignette = mix(1.0, pow(vig_raw, 0.25), vignette_strength);

	col *= scanline_factor * vignette * brightness_boost;
	col *= bezel_mask;

	COLOR = vec4(col, 1.0);
}
