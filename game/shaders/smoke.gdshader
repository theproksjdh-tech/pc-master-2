shader_type canvas_item;
// Flux smoke: a thin thread that breaks into curls.
uniform float amount = 0.0;
uniform float clock = 0.0;
uniform float wide = 0.05;
float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x - 0.5;
	x += (vn(vec2(y * 2.6 - clock * 0.8, 3.0)) - 0.5) * 0.75 * y;
	x += (vn(vec2(y * 7.0 - clock * 1.6, 8.0)) - 0.5) * 0.16 * y;
	float w = wide + 0.17 * y;
	float b = exp(-x * x / (w * w));
	float n = 0.65 * vn(vec2(x * 7.0, y * 5.0 - clock * 1.5)) + 0.35 * vn(vec2(x * 16.0 + 4.0, y * 12.0 - clock * 2.4));
	float a = b * smoothstep(0.18, 0.85, n + 0.35 * (1.0 - y)) * pow(1.0 - y, 1.25) * smoothstep(0.0, 0.05, y);
	COLOR = vec4(0.88, 0.91, 0.94, a * amount * 0.62);
}
