shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Multitud de soldados: cada instancia se posa sobre el terreno en la GPU leyendo la textura
// de alturas, y camina moviendo las piernas en el vertex shader (sin coste de CPU por soldado).
// Supone que la formación solo gira sobre Y y está a y = 0. El color viene del vértice (paleta
// del modelo) multiplicado por `tint` (color de facción).

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform float crouch = 0.0; // 0 de pie, 1 pegados al suelo
uniform vec4 tint : source_color = vec4(1.0);
uniform float walk = 0.0; // 0 = parado, 1 = camina
uniform float lean = 0.0; // 0 = paso normal, 1 = carga (inclinados y más rápido)
uniform float use_height = 1.0; // 0 = sin leer la textura de alturas (solo para medir su coste)
uniform float flat_height = 60.0;
uniform float gain = 1.7; // compensa la luz tenue de la escena para que el caqui se lea a distancia
#include "res://view/crowd_lag.gdshaderinc"

varying vec3 v_color;
varying float v_var;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 origin = MODEL_MATRIX[3].xyz;
	VERTEX *= crowd_grow(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	vec3 lag_local = vec3(0.0);  // se suma al final: la animación de las piernas usa VERTEX.x sin mover
	vec3 placed = crowd_apply_lag(lag_local, MODEL_MATRIX, id, height_tex, terrain_origin, terrain_size);
	vec2 uv = (placed.xz - terrain_origin) / terrain_size;
	float h = use_height > 0.5 ? textureLod(height_tex, uv, 0.0).r : flat_height;
	float rnd = fract(id * 0.61803);
	float rnd2 = fract(id * 0.7548777 + 0.31);
	// Agachados: 0..0,6 asoman o se encogen; más de 0,6, la mayoría se tira cuerpo a tierra (los demás, de rodillas)
	float prone = crouch > 0.6 ? (rnd2 < 0.75 ? 1.0 : 0.0) : 0.0;
	float squat = crouch > 0.6 ? (prone > 0.5 ? 0.0 : 0.55) : crouch;
	VERTEX.y *= 1.0 - 0.75 * squat;
	float bob = 0.0;
	float t = TIME;
	if (walk > 0.5 && crouch < 0.5) {
		// Paso: cada uno a su ritmo y con su zancada; al cargar, inclinados y más rápido; las piernas se
		// levantan al avanzar, los brazos contrarios a las piernas y el torso se mece.
		float rate = mix(5.4, 7.6, lean) * (0.9 + 0.2 * rnd);
		float phase = t * rate + id * 1.7;
		float s = sin(phase);
		float side = VERTEX.x >= 0.0 ? 1.0 : -1.0;
		float legw = 1.0 - smoothstep(0.1, 0.85, VERTEX.y);  // 1 en los pies, 0 de la cintura arriba
		float stride = 0.24 + 0.10 * lean + 0.05 * rnd2;
		VERTEX.z += sin(phase + (side > 0.0 ? 3.14159 : 0.0)) * stride * legw;
		VERTEX.y += max(0.0, sin(phase + (side > 0.0 ? 3.14159 : 0.0) + 1.2)) * 0.10 * legw;
		float upper = smoothstep(0.8, 1.2, VERTEX.y);
		// brazos: lejos del eje y a la altura del pecho
		float arm = smoothstep(0.17, 0.24, abs(VERTEX.x)) * upper;
		VERTEX.z += s * side * 0.11 * arm;
		// inclinación hacia delante del torso y cabeza (más al cargar) y balanceo
		float leanamt = (0.10 + 0.20 * lean) * (0.85 + 0.3 * rnd);
		VERTEX.z -= (VERTEX.y - 0.7) * leanamt * upper;
		VERTEX.x += sin(phase + 1.57) * 0.035 * upper * (VERTEX.y - 0.7);
		bob = abs(s) * (0.035 + 0.025 * lean);
	} else if (prone > 0.5) {
		// Cuerpo a tierra: se tumban hacia delante sobre los pies (la cabeza apunta a -Z, donde mira)
		float a = clamp(crouch, 0.0, 1.0) * 1.38;
		float ca = cos(a);
		float sa = sin(a);
		float y0 = VERTEX.y;
		float z0 = VERTEX.z;
		VERTEX.y = y0 * ca + z0 * sa + 0.10;
		VERTEX.z = z0 * ca - y0 * sa;
		// respiran y se agitan un poco
		VERTEX.y += sin(t * 2.2 + id) * 0.012 * (y0 > 0.8 ? 1.0 : 0.0);
	} else if (crouch < 0.5) {
		// Parados: respiran, cambian el peso de pie y miran a los lados (todo el cuerpo gira un poco)
		float turn = sin(t * 0.37 + id * 2.3) * 0.16;
		float c2 = cos(turn);
		float s2 = sin(turn);
		float x0 = VERTEX.x;
		float z0 = VERTEX.z;
		VERTEX.x = x0 * c2 + z0 * s2;
		VERTEX.z = z0 * c2 - x0 * s2;
		bob = sin(t * 1.6 + id * 3.1) * 0.012;
		VERTEX.x += sin(t * 0.5 + id) * 0.02 * smoothstep(0.5, 1.2, VERTEX.y);
	}
	VERTEX.y += (h - origin.y) + bob + crowd_lift(placed, CAMERA_POSITION_WORLD);
	VERTEX += lag_local;
	v_color = COLOR.rgb; // ya en lineal (LowPoly lo guarda así)
	v_var = fract(id * 0.61803);
}

void fragment() {
	ALBEDO = v_color * tint.rgb * gain * (0.85 + 0.3 * v_var);
	ROUGHNESS = 1.0;
}
