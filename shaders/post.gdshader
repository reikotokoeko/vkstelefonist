shader_type canvas_item;

// Постэффект поверх всего: зерно, виньетка, сбои картинки, красный оттенок страха.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform float grain = 0.07;
uniform float vignette = 0.6;
uniform float glitch = 0.0;
uniform float dim = 1.0;
uniform float tint_amount = 0.0;
uniform vec4 tint_color : source_color = vec4(0.55, 0.02, 0.02, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float row = floor(uv.y * 72.0);
	float t = floor(TIME * 14.0);
	float g = step(0.965, hash(vec2(row, t))) * glitch;
	uv.x += g * 0.06 * (hash(vec2(row, t + 7.0)) - 0.5);
	vec3 c = texture(screen_tex, uv).rgb;
	// небольшое цветовое смещение при сбое
	c.r = mix(c.r, texture(screen_tex, uv + vec2(0.004, 0.0) * glitch).r, step(0.01, glitch));
	float n = hash(FRAGCOORD.xy + vec2(floor(TIME * 24.0) * 3.1, 0.0)) - 0.5;
	c += n * grain;
	float v = smoothstep(0.95, 0.2, distance(SCREEN_UV, vec2(0.5)));
	c *= mix(1.0, v, vignette);
	// слабые строки развёртки
	c *= 0.94 + 0.06 * step(0.5, fract(FRAGCOORD.y * 0.5));
	c = mix(c, c * tint_color.rgb * 2.2, tint_amount);
	c *= dim;
	COLOR = vec4(c, 1.0);
}
