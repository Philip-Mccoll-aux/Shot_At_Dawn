shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Multitud de soldados: cada instancia se posa sobre el terreno en la GPU leyendo la textura
// de alturas, así la CPU solo mueve un nodo por formación.
// Supone que el nodo de la formación no tiene rotación ni escala y está a y = 0.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform vec4 albedo : source_color = vec4(0.35, 0.32, 0.2, 1.0);
uniform float walk = 0.0; // 0 = parado, 1 = camina
uniform float body_lift = 0.85;

varying float v_var;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 uv = (origin.xz - terrain_origin) / terrain_size;
	float h = textureLod(height_tex, uv, 0.0).r;
	float bob = walk * abs(sin(TIME * 5.0 + float(INSTANCE_ID) * 1.7)) * 0.07;
	VERTEX.y += body_lift + (h - origin.y) + bob;
	v_var = fract(float(INSTANCE_ID) * 0.61803);
}

void fragment() {
	ALBEDO = albedo.rgb * (0.8 + 0.4 * v_var);
	ROUGHNESS = 1.0;
}
