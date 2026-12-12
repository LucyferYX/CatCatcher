// Glowing ink line on the ground, styled like the HUD ink ring:
// white middle -> cyan band -> soft cyan glow that fades out.
// Drawn on a flat quad that covers the line; every pixel looks up its distance
// to the line, so ends and corners are round and overlaps never darken.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

const int MAX_PTS = 256;
uniform vec3 pts[256];               // x, z on the ground; third value = width factor (taper)
uniform int count = 0;
uniform bool closed = false;
uniform float width = 0.14;          // width of the bright band (m) at width factor 1
uniform float core_ratio = 0.35;     // white middle, as a part of the band
uniform float glow_reach = 4.0;      // glow ends this many band half-widths outside the band
uniform float glow_strength = 0.75;
uniform float opacity = 1.0;
uniform vec4 core_color : source_color = vec4(0.85, 0.96, 1.0, 1.0);
uniform vec4 band_color : source_color = vec4(0.38, 0.9, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.33, 0.78, 1.0, 1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = world_xz;
	float best = 1e9;                // distance / local half band width (0 = middle, 1 = band edge)
	if (count == 1) {
		best = length(p - pts[0].xy) / max(0.5 * width * pts[0].z, 1e-4);
	}
	int segs = closed ? count : count - 1;
	for (int i = 0; i < segs; i++) {
		vec3 a = pts[i];
		vec3 b = pts[(i + 1) % count];
		vec2 ab = b.xy - a.xy;
		float t = clamp(dot(p - a.xy, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
		float d = length(p - (a.xy + ab * t));
		float hw = 0.5 * width * mix(a.z, b.z, t);
		best = min(best, d / max(hw, 1e-4));
	}
	float aa = fwidth(best);
	float band = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, best);
	float core = 1.0 - smoothstep(core_ratio - aa, core_ratio + aa, best);
	float s = clamp((best - 1.0) / glow_reach, 0.0, 1.0);
	float glow = glow_strength * (1.0 - s) * (1.0 - s);
	vec3 col = mix(band_color.rgb, core_color.rgb, core);
	col = mix(glow_color.rgb, col, band);
	ALBEDO = col;
	ALPHA = max(band, glow) * opacity;
}
