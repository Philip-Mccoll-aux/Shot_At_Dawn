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
	VERTEX.y *= 1.0 - 0.75 * crouch;
	float bob = 0.0;
	if (walk > 0.5 && crouch < 0.5) {
		float phase = TIME * 6.0 + id * 1.7;
		float leg = smoothstep(0.85, 0.1, VERTEX.y);
		float side = VERTEX.x >= 0.0 ? 3.14159 : 0.0;
		VERTEX.z += sin(phase + side) * 0.20 * leg;
		bob = abs(sin(phase)) * 0.04;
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
