shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Manchas sobre el terreno (cráteres): un disco plano con el color y la transparencia pintados en los
// vértices, posado sobre el suelo leyendo la textura de alturas. Cuesta muy poco y da la sensación de
// terreno bombardeado sin tocar la malla del terreno.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform float lift = 0.3;

varying vec4 v_col;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 uv = (origin.xz - terrain_origin) / terrain_size;
	float extra = min(distance(origin, CAMERA_POSITION_WORLD) * 0.0016, 1.2);  // ver ground_drape.gdshader
	VERTEX.y += textureLod(height_tex, uv, 0.0).r - origin.y + lift + extra;
	v_col = COLOR;
}

void fragment() {
	ALBEDO = v_col.rgb;
	ALPHA = v_col.a;
}
