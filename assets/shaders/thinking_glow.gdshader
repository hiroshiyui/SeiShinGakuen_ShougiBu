// The "now thinking" effect around a rounded portrait, like a slow tide:
// a border that swells and fades while two crests travel around it, and
// ripples that spread outwards from it.
//
// Drawn on a Control that is `margin` px larger than the portrait on every
// side and lies behind it. `size` is that Control's size (see
// ThinkingGlow.gd).
shader_type canvas_item;

uniform vec2 size = vec2(192.0, 192.0);
uniform float margin = 48.0;
uniform float radius = 6.0;
uniform float elapsed = 0.0; // seconds since the thinking began
uniform float motion : hint_range(0.0, 1.0) = 1.0; // 0 = a still border
uniform vec4 low_color : source_color = vec4(0.90, 0.60, 0.16, 1.0);
uniform vec4 high_color : source_color = vec4(1.0, 0.88, 0.45, 1.0);
uniform vec4 shade_color : source_color = vec4(0.20, 0.09, 0.02, 1.0);

const float BREATH = 3.2; // seconds
const float LAP = 8.0; // seconds
const float CRESTS = 2.0;
const float RIPPLE_LIFE = 2.4; // seconds from the portrait to the margin
const int RIPPLES = 2; // on screen at once

varying vec2 v_local;

void vertex() {
	v_local = VERTEX;
}

// `over` drawn on top of `under`, neither premultiplied.
vec4 blend(vec4 under, vec4 over) {
	float a = over.a + under.a * (1.0 - over.a);
	return vec4((over.rgb * over.a + under.rgb * under.a * (1.0 - over.a)) / max(a, 0.001), a);
}

// A gold line of half-width `w` at `offset` from its middle, with a soft
// dark edge that keeps it visible on a bright background.
vec4 gold_line(float offset, float w, vec3 gold, float alpha) {
	float d = abs(offset) - w;
	vec4 shade = vec4(shade_color.rgb, 0.45 * alpha * (1.0 - smoothstep(0.0, 4.0, d)));
	return blend(shade, vec4(gold, alpha * (1.0 - smoothstep(-0.7, 0.7, d))));
}

void fragment() {
	vec2 p = v_local - size * 0.5;
	vec2 half_size = size * 0.5 - vec2(margin);
	vec2 q = abs(p) - (half_size - vec2(radius));
	// Distance to the portrait's edge, positive outside.
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;

	float breath = 0.5 - 0.5 * cos(TAU * elapsed / BREATH);
	float wave = 0.5 + 0.5 * sin(CRESTS * (atan(p.y, p.x) - TAU * elapsed / LAP));
	float tide = mix(0.5, breath * (0.4 + 0.6 * wave), motion);

	vec4 result = vec4(0.0);
	for (int i = 0; i < RIPPLES; i++) {
		float age = elapsed / RIPPLE_LIFE - float(i) / float(RIPPLES);
		if (age < 0.0) {
			continue;
		}
		age = fract(age);
		// Fast at first, then slowing down, like a ring on water.
		float reach = (margin - 6.0) * (1.0 - (1.0 - age) * (1.0 - age));
		float fade = (1.0 - age) * smoothstep(0.0, 0.1, age) * motion;
		result = blend(result, gold_line(dist - reach, mix(2.5, 1.2, age),
			high_color.rgb, fade * (0.7 + 0.3 * wave)));
	}

	vec3 gold = mix(low_color.rgb, high_color.rgb, tide);
	float glow = pow(clamp(1.0 - dist / 24.0, 0.0, 1.0), 1.5) * tide * 0.8;
	result = blend(result, vec4(gold, glow));
	float width = mix(4.0, 9.0, tide);
	result = blend(result, gold_line(dist, width, gold, mix(0.8, 1.0, tide)));
	COLOR = vec4(result.rgb, result.a * COLOR.a);
}
