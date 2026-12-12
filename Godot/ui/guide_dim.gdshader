shader_type canvas_item;
// Guide card background: the whole screen is blurred and darkened, except a rounded
// rectangle ("hole") around the thing the card talks about. A cyan outline marks the hole.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec4 hole = vec4(0.0);              // x, y, width, height in pixels; width 0 = no hole
uniform float pad = 10.0;                   // extra room around the hole
uniform float radius = 18.0;                // corner radius of the hole
uniform float blur_px = 5.0;
uniform float dim = 0.5;                    // 0 = not darkened, 1 = black
uniform float fade = 1.0;                   // 0..1, for fading in
uniform vec4 ring_color : source_color = vec4(0.38, 0.9, 1.0, 1.0);

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec3 blurred(vec2 uv, vec2 px) {
	vec3 sum = vec3(0.0);
	float wsum = 0.0;
	for (int i = 0; i < 32; i++) {
		float t = (float(i) + 0.5) / 32.0;
		float angle = float(i) * 2.39996;
		vec2 offset = vec2(cos(angle), sin(angle)) * sqrt(t) * blur_px * px;
		float w = 1.0 - 0.6 * t;
		sum += texture(screen_tex, uv + offset).rgb * w;
		wsum += w;
	}
	return sum / wsum;
}

void fragment() {
	vec3 bg = blurred(SCREEN_UV, SCREEN_PIXEL_SIZE) * (1.0 - dim);
	float d = 1000.0;                       // distance to the hole's edge (negative = inside)
	if (hole.z > 0.0) {
		d = rounded_box(local_pos - (hole.xy + hole.zw * 0.5), hole.zw * 0.5 + pad, radius);
	}
	float outside = clamp(0.5 + d, 0.0, 1.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0);
	float ring = (1.0 - smoothstep(0.0, 1.5, abs(d - 1.5))) * pulse;
	float glow = d > 0.0 ? exp(-d * 0.12) * 0.35 * pulse : 0.0;
	vec3 col = mix(bg, ring_color.rgb, clamp(ring + glow, 0.0, 1.0));
	COLOR = vec4(col, max(outside, ring) * fade);
}
