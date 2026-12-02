shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Sombra falsa (mancha oscura difuminada) bajo cada soldado. Cuesta casi nada comparada con
// las sombras reales, que en la Raspberry Pi 4B restan ~28 fps.
// Se posa sobre el terreno igual que los soldados, con un pequeño margen para no hundirse.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform float opacity = 0.42;
uniform float lift = 0.25;
#include "res://view/crowd_lag.gdshaderinc"

varying float v_a;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	VERTEX *= crowd_grow(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	vec3 placed = crowd_apply_lag(VERTEX, MODEL_MATRIX, float(INSTANCE_ID), height_tex, terrain_origin, terrain_size);
	vec2 uv = (placed.xz - terrain_origin) / terrain_size;
	float h = textureLod(height_tex, uv, 0.0).r;
	VERTEX.y += (h - origin.y) + lift + crowd_lift(placed, CAMERA_POSITION_WORLD);
	v_a = COLOR.a;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = opacity * v_a;
}
