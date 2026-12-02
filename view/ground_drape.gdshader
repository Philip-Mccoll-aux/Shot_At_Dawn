shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Franjas pintadas sobre el terreno (caminos): a diferencia de los cráteres, cada vértice lee la altura
// del suelo en su propio punto, así una franja larga sigue las lomas en vez de quedar enterrada.
// La instancia solo gira sobre Y (sin escala vertical): subir el vértice en el mundo es subirlo en local.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform float lift = 0.12;

varying vec4 v_col;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = (wp.xz - terrain_origin) / terrain_size;
	// De lejos el terreno usa una malla más gruesa que la textura de alturas: se sube la franja con la
	// distancia para que no quede enterrada (vista desde arriba, la altura extra no se nota).
	// La misma cuenta que los soldados y los objetos (crowd_lift, prop.gdshader): así las manchas nunca
	// quedan por encima de los pies de quien camina sobre ellas.
	float extra = min(distance(wp, CAMERA_POSITION_WORLD) * 0.0016, 1.2);
	VERTEX.y += textureLod(height_tex, uv, 0.0).r - wp.y + lift + extra;
	v_col = COLOR;
}

void fragment() {
	ALBEDO = v_col.rgb;
	ALPHA = v_col.a;
}
