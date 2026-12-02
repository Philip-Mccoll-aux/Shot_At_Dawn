shader_type sky;

// Cielo cubierto de campo de batalla: degradado sucio del horizonte al cénit y capa de nubes
// de ruido que se desplaza despacio. Godot solo ejecuta este shader en los píxeles sin geometría,
// así que cuesta muy poco aunque el cielo se vea poco (la cámara casi siempre mira hacia abajo).
// `coverage` = 0 desactiva las nubes (degradado liso, más barato).

uniform vec3 horizon_color : source_color = vec3(0.60, 0.57, 0.50);
uniform vec3 zenith_color : source_color = vec3(0.34, 0.38, 0.44);
uniform vec3 ground_color : source_color = vec3(0.50, 0.47, 0.41);
uniform vec3 cloud_light : source_color = vec3(0.80, 0.78, 0.72);
uniform vec3 cloud_dark : source_color = vec3(0.28, 0.29, 0.32);
uniform float coverage = 0.6;
uniform float wind = 0.004;
uniform float now = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	if (d.y <= 0.0) {
		COLOR = ground_color;  // por debajo del horizonte: calima del suelo
	} else {
		vec3 col = mix(horizon_color, zenith_color, pow(d.y, 0.55));
		if (coverage > 0.01) {
			vec2 uv = d.xz / (d.y + 0.12) * 1.3 + vec2(now * wind, now * wind * 0.4);
			float c = fbm(uv);
			float m = smoothstep(1.0 - coverage, 1.0 - coverage + 0.25, c);
			float shade = smoothstep(0.35, 0.85, c);
			vec3 cc = mix(cloud_light, cloud_dark, shade * 0.8);
			col = mix(col, cc, m * smoothstep(0.02, 0.22, d.y) * 0.92);
		}
		COLOR = col;
	}
}
