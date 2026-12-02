shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Objetos del campo de batalla (modelos con el color y la oclusión ya pintados en los vértices).
// Cada instancia varía un poco de tono para que las repeticiones no se noten.

uniform float gain = 1.7; // compensa la luz tenue de la escena (igual que en los soldados)

varying vec3 v_color;

void vertex() {
	// De lejos el terreno usa una malla más gruesa que puede quedar hasta ~0,9 m por encima de la altura
	// real: se sube el objeto un poco con la distancia para que no quede enterrado (desde arriba no se nota).
	vec3 origin = MODEL_MATRIX[3].xyz;
	float lift = min(distance(origin, CAMERA_POSITION_WORLD) * 0.0016, 1.2);
	float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 1e-4);
	VERTEX += transpose(mat3(MODEL_MATRIX)) * vec3(0.0, lift, 0.0) / s2;
	float v = fract(float(INSTANCE_ID) * 0.61803);
	v_color = COLOR.rgb * (0.88 + 0.24 * v);
}

void fragment() {
	ALBEDO = v_color * gain;
	ROUGHNESS = 1.0;
}
