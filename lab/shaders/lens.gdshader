shader_type canvas_item;
// Round magnifier: circular cut, slight barrel distortion, darker rim and a soft light ring.

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	if (r > 1.0) {
		discard;
	}
	vec2 uv = 0.5 + d * (0.86 + 0.14 * r * r);
	vec4 c = texture(TEXTURE, uv);
	float vig = smoothstep(1.0, 0.7, r);
	c.rgb *= mix(0.45, 1.08, vig);
	// ring light reflection
	c.rgb += vec3(1.0, 0.98, 0.9) * smoothstep(0.86, 0.93, r) * smoothstep(1.0, 0.93, r) * 0.25;
	COLOR = vec4(c.rgb, 1.0);
}
