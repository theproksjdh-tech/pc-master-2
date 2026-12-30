shader_type canvas_item;
// One solder joint seen from above: pad film, flux, solder that melts, shines, goes dull or chars.
uniform sampler2D shiny : filter_linear;
uniform sampler2D dullm : filter_linear;
uniform float amt = 0.0;    // 0.8 a good fillet, over 1.0 a ball
uniform float melt = 0.0;
uniform float dull = 0.0;
uniform float hot = 0.0;
uniform float flux = 0.0;
uniform float burn = 0.0;
uniform float tin = 0.0;    // the pad has been tinned
uniform float sq = 0.0;     // 0 round pad, 1 rectangular
uniform float ball = 0.0;
uniform float seed = 0.0;
uniform float clock = 0.0;
uniform vec2 asp = vec2(1.0);
uniform vec2 lead = vec2(0.0);
const float EXT = 1.9;

float h21(vec2 p) { p = fract(p * vec2(123.34, 345.45)); p += dot(p, p + 34.345); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float metric(vec2 p) {
	vec2 q = p * p;
	return mix(length(p), pow(q.x * q.x + q.y * q.y, 0.25), sq);
}
float radius(vec2 p) {
	return clamp(0.45 + amt * 0.52, 0.4, 1.35) * (0.97 + 0.10 * (vn(p * 1.7 + seed) - 0.5) * (1.0 + dull));
}
float height(vec2 p) {
	float t = clamp(metric(p) / radius(p), 0.0, 1.0);
	float fil = pow(1.0 - t, 1.35) * (0.45 + 0.5 * amt);
	float dome = sqrt(max(0.0, 1.0 - t * t)) * (0.45 + 0.35 * amt);
	float h = mix(fil, dome, clamp(max(ball, smoothstep(0.85, 1.15, amt)) + melt * 0.35, 0.0, 1.0));
	if (dot(lead, lead) > 0.1) {
		float al = dot(p, lead); float ac = abs(dot(p, vec2(-lead.y, lead.x)));
		h = max(h, 0.42 * smoothstep(0.55, 0.30, ac) * smoothstep(-0.45, 0.1, al) * step(t, 0.999));
	}
	h += (vn(p * 5.0 + seed * 3.0) - 0.5) * 0.10 * dull * (1.0 - melt);
	h += melt * 0.018 * sin(metric(p) * 13.0 - clock * 9.0) * (1.0 - t);
	return h;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * EXT;
	vec3 col = vec3(0.0);
	float a = 0.0;
	float d = metric(p);
	// char around an overheated pad
	float ch = burn * smoothstep(1.75, 0.8, length(p) + 0.35 * (vn(p * 3.0 + seed) - 0.5));
	col = vec3(0.10, 0.055, 0.02); a = ch * 0.75;
	// flux: an amber puddle with a wet rim, it boils when hot
	float e = 1.42 + 0.34 * (vn(p * 1.25 + seed * 1.7) - 0.5) + hot * 0.12;
	float l = mix(length(p), d, sq * 0.75);
	float fa = smoothstep(e, e - 0.10, l) * flux;
	if (fa > 0.0) {
		vec2 dir = p / max(l, 0.001);
		vec2 nf = dir * smoothstep(e - 0.42, e, l) * 0.75 + (vec2(vn(p * 3.0 + clock * hot), vn(p * 3.0 + 9.0 - clock * hot)) - 0.5) * 0.22;
		float bub = 0.0;
		vec2 g = p * 4.5 + vec2(0.0, clock * 0.6); vec2 c = floor(g); vec2 f = fract(g) - 0.5;
		float ph = fract(h21(c + seed) * 7.0 + clock * 1.8);
		float br = length(f - (vec2(h21(c + 3.0), h21(c + 7.0)) - 0.5) * 0.4);
		bub = smoothstep(0.07, 0.0, abs(br - 0.30 * ph)) * (1.0 - ph) * smoothstep(0.35, 0.7, hot);
		vec3 am = mix(vec3(0.66, 0.36, 0.07), vec3(0.24, 0.10, 0.02), clamp(burn + hot * 0.35, 0.0, 1.0));
		vec3 sp = texture(shiny, 0.5 + 0.49 * nf).rgb;
		vec3 fc = am * (0.75 + 0.35 * sp.r) + vec3(smoothstep(0.80, 1.0, sp.g)) * 0.75 + bub * 0.45;
		float k = fa * clamp(0.46 + 0.25 * smoothstep(e - 0.25, e, l) + bub * 0.4 + smoothstep(0.8, 1.0, sp.g) * 0.4, 0.0, 1.0);
		col = mix(col, fc, k / max(k + a * (1.0 - k), 0.001)); a = k + a * (1.0 - k);
	}
	// a thin film of tin stays on a cleaned pad
	float film = tin * smoothstep(0.98, 0.90, d) * (0.82 + 0.14 * vn(p * 4.0 + seed));
	if (film > 0.0) {
		vec3 fm = texture(dullm, 0.5 + 0.22 * (vec2(vn(p * 6.0), vn(p * 6.0 + 5.0)) - 0.5) - 0.06 * p).rgb;
		col = mix(col, fm, film); a = max(a, film);
	}
	if (amt > 0.03) {
		float R = radius(p);
		// contact shadow
		float sh = 0.45 * smoothstep(R + 0.24, R - 0.05, metric(p - vec2(0.05, 0.10)));
		col = mix(col, vec3(0.01), sh * (1.0 - 0.0)); a = max(a, sh);
		float body = smoothstep(R, R - 0.045, d);
		if (body > 0.0) {
			float q = 0.035;
			float h0 = height(p);
			vec3 n = normalize(vec3(-(height(p + vec2(q, 0.0)) - h0) / q, -(height(p + vec2(0.0, q)) - h0) / q, 0.95));
			vec2 uv = 0.5 + 0.485 * n.xy;
			float ro = clamp(max(dull, 0.38 * (1.0 - melt)) * (1.0 - 0.9 * melt), 0.0, 1.0);
			vec3 m = mix(texture(shiny, uv).rgb, texture(dullm, uv).rgb, ro);
			m *= mix(vec3(1.06), vec3(0.74, 0.72, 0.69), dull * (1.0 - melt));
			m *= 1.0 - 0.10 * dull * vn(p * 14.0);
			m *= mix(1.0, 0.55, smoothstep(R - 0.16, R, d) * (1.0 - melt * 0.4));
			m += vec3(0.30, 0.10, 0.015) * hot * hot * (0.35 + 0.65 * h0);
			m = mix(m, m * vec3(0.45, 0.34, 0.26), burn * 0.8);
			col = mix(col, m, body); a = max(a, body);
		}
	}
	COLOR = vec4(col, a) * COLOR.a;
	COLOR.rgb = col;
}
