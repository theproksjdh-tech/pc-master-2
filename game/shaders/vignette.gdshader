shader_type canvas_item;
// The eyepiece: dark corners, a warm light from the bottom heater.
uniform float warm = 0.0;
uniform float ratio = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, ratio);
	float d = length(p) / length(vec2(0.5, 0.5 * ratio));
	float v = smoothstep(0.55, 1.05, d) * 0.62;
	COLOR = vec4(mix(vec3(0.0), vec3(0.9, 0.28, 0.05), warm * smoothstep(0.35, 0.0, v)), max(v, warm * 0.07));
}
