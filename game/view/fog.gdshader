shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Fog-of-war overlay. Samples a low-resolution visibility texture (alpha =
// 1 hidden, 0.62 seen-but-not-visible, 0 visible) and draws a dark veil with
// a soft noisy edge. Kept deliberately cheap for mobile GPUs.

uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform float edge_softness : hint_range(0.0, 1.0) = 0.55;
uniform vec4 fog_color : source_color = vec4(0.02, 0.03, 0.035, 0.9);
uniform vec4 edge_color : source_color = vec4(0.05, 0.07, 0.08, 0.0);
uniform float noise_amount : hint_range(0.0, 1.0) = 0.18;
uniform float time_scale : hint_range(0.0, 4.0) = 0.6;

varying vec2 v_uv;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_uv = UV;
}

void fragment() {
	// Bilinear-smooth the low-res visibility grid so the veil has no hard steps.
	float a = texture(fog_tex, v_uv).a;
	a = smoothstep(0.0, 1.0, a);
	float soft = smoothstep(0.18, 0.72, a);
	a = mix(a, soft, edge_softness);
	// Dither the edge so blocky tiles read as drifting dust.
	float n = hash(floor(v_uv * 96.0) + floor(TIME * time_scale));
	a = clamp(a + (n - 0.5) * noise_amount * 0.25, 0.0, 1.0);
	ALBEDO = mix(edge_color.rgb, fog_color.rgb, smoothstep(0.15, 0.85, a));
	ALPHA = clamp(a * fog_color.a, 0.0, 1.0);
	// Faint dust tint so explored-but-not-visible ground still reads as terrain
	// under a veil rather than as a flat plate.
	EMISSION = fog_color.rgb * 0.02;
}
