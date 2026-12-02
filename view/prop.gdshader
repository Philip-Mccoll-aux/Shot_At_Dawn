shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

// Objetos del campo de batalla (modelos con el color y la oclusión ya pintados en los vértices).
// Cada instancia varía un poco de tono para que las repeticiones no se noten.

uniform float gain = 1.7; // compensa la luz tenue de la escena (igual que en los soldados)

varying vec3 v_color;

void vertex() {
	float v = fract(float(INSTANCE_ID) * 0.61803);
	v_color = COLOR.rgb * (0.88 + 0.24 * v);
}

void fragment() {
	ALBEDO = v_color * gain;
	ROUGHNESS = 1.0;
}
