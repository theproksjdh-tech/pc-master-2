shader_type spatial;
// Thermal paste painted onto a contact face (CPU lid or cooler base) as a material overlay.
// mask.r = old dried paste, mask.g = smeared film, mask.b = fresh paste. Coordinates come from
// the object-space position on the face, so the same mask works for any CPU or cooler model.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D mask : filter_linear;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 center;
uniform float half_size = 0.017;
uniform float face_z = 0.0;
uniform float face_dir = 1.0;
// maps world space into the frame the face was modelled in (case space at the part's resting pose)
uniform mat4 ref_inv = mat4(1.0);

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	mat4 m = ref_inv * MODEL_MATRIX;
	opos = (m * vec4(VERTEX, 1.0)).xyz;
	onrm = normalize((m * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv = (opos.xy - center.xy) / (2.0 * half_size) + 0.5;
	bool on_face = onrm.z * face_dir > 0.7 && abs(opos.z - face_z) < 0.0013
		&& uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0;
	if (!on_face) {
		discard;
	}
	vec4 m = texture(mask, uv);
	float n = texture(noise_tex, uv * 1.7).r;
	float n2 = texture(noise_tex, uv * 2.6 + 0.37).r;
	float n3 = texture(noise_tex, uv * 5.0 + 0.11).r;
	// old dried paste: dull grey, lighter flaky crust at the thin rim, hairline cracks
	float thick = smoothstep(0.03, 0.22, m.r);
	vec3 old_c = mix(vec3(0.27, 0.28, 0.31), vec3(0.44, 0.45, 0.49), n2);
	old_c = mix(old_c, vec3(0.55, 0.55, 0.57), (1.0 - smoothstep(0.1, 0.5, m.r)) * 0.6);
	float crack = 1.0 - smoothstep(0.0, 0.018, abs(n - 0.5));
	old_c *= 1.0 - crack * 0.5 * smoothstep(0.25, 0.6, m.r);
	old_c *= 0.92 + 0.16 * n3;
	// greasy film left by a dry towel: grey streaky haze
	float streak = texture(noise_tex, vec2(uv.x * 0.8, uv.y * 7.0)).r;
	float film = clamp(m.g, 0.0, 1.0) * (0.28 + 0.4 * streak);
	// fresh paste: glossy silver-grey, shaded from its own height so blobs look raised
	float e = 1.0 / 96.0;
	float hb = m.b;
	float gx = texture(mask, uv + vec2(e, 0.0)).b - texture(mask, uv - vec2(e, 0.0)).b;
	float gy = texture(mask, uv + vec2(0.0, e)).b - texture(mask, uv - vec2(0.0, e)).b;
	float shade = clamp(1.0 + (-gx + gy) * 2.2, 0.55, 1.45);
	float fresh = smoothstep(0.03, 0.12, hb);
	vec3 fresh_c = mix(vec3(0.30, 0.31, 0.34), vec3(0.42, 0.43, 0.47), smoothstep(0.1, 0.9, hb)) * shade;
	fresh_c *= 0.96 + 0.08 * n3;
	vec3 col = vec3(0.42, 0.43, 0.47);
	float a = film;
	col = mix(col, old_c, thick);
	a = max(a, thick * 0.97);
	col = mix(col, fresh_c, fresh);
	a = max(a, fresh);
	ALBEDO = col;
	ALPHA = a;
	ROUGHNESS = mix(mix(0.8, 0.9, thick), 0.28, fresh);
	METALLIC = mix(0.0, 0.15, fresh);
	SPECULAR = mix(0.25, 0.55, fresh);
}
