shader_type spatial;
// Dust film over a part (material overlay). The mask is the workshop's 3D dust grid (32 x 32 x 16 voxels
// packed as 4 x 4 slices into 128 px): brushing or blowing clears voxels, so cleaned spots lose their dust.
// Dust settles thicker on upward faces.
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float amount : hint_range(0.0, 1.0) = 0.5;
uniform vec3 grid_min = vec3(-0.24, -0.02, -0.12);
uniform vec3 grid_size = vec3(0.48, 0.52, 0.26);

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	onrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float slice(vec2 uv, float z) {
	vec2 cell = vec2(mod(z, 4.0), floor(z / 4.0));
	vec2 p = clamp(uv, vec2(0.5 / 32.0), vec2(1.0 - 0.5 / 32.0));
	return texture(mask, (cell + p) / 4.0).r;
}

float dirt_at(vec3 p) {
	vec3 u = clamp((p - grid_min) / grid_size, 0.0, 1.0);
	float z = clamp(u.z * 16.0 - 0.5, 0.0, 15.0);
	float z0 = floor(z);
	return mix(slice(u.xy, z0), slice(u.xy, min(z0 + 1.0, 15.0)), z - z0);
}

void fragment() {
	float m = dirt_at(opos + onrm * 0.004);
	float up = max(onrm.y, 0.0);
	float n1 = texture(noise_tex, opos.xy * 9.0 + vec2(opos.z * 7.3, 0.0)).r;
	float n2 = texture(noise_tex, opos.xz * 27.0 + vec2(0.31, opos.y * 23.0)).r;
	float fluff = texture(noise_tex, opos.xy * 41.0 + opos.zx * 37.0).r;
	float d = amount * m * (0.7 + 0.6 * up);
	float n = n1 * 0.55 + n2 * 0.45;
	float cover = smoothstep(0.72 - d * 0.45, 0.95 - d * 0.35, n);
	float a = clamp(cover * (0.25 + 0.5 * d) + d * 0.34 + step(0.74, fluff) * d * 0.35, 0.0, 0.9) * smoothstep(0.02, 0.12, m);
	if (a < 0.02) {
		discard;
	}
	ALBEDO = mix(vec3(0.4, 0.35, 0.28), vec3(0.66, 0.6, 0.5), clamp(n2 + fluff - 0.5, 0.0, 1.0));
	ALPHA = a;
	ROUGHNESS = 1.0;
}
