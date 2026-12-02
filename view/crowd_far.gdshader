shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

// Impostor lejano de un soldado: dos planos cruzados (8 triángulos, 12 vértices) con degradado de
// color vertical. Sin animación ni conversiones de color: el vértice solo lee la altura del suelo.
// Se usa a partir de `lod2_switch` metros, donde un soldado ocupa pocos píxeles.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(1000.0);
uniform float crouch = 0.0; // 0 de pie, 1 pegados al suelo
uniform float gain = 1.7;
#include "res://view/crowd_lag.gdshaderinc"

varying vec3 v_color;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	VERTEX *= crowd_grow(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	vec3 placed = crowd_apply_lag(VERTEX, MODEL_MATRIX, float(INSTANCE_ID), height_tex, terrain_origin, terrain_size);
	vec2 uv = (placed.xz - terrain_origin) / terrain_size;
	VERTEX.y *= 1.0 - 0.75 * crouch;
	VERTEX.y += textureLod(height_tex, uv, 0.0).r - origin.y + crowd_lift(placed, CAMERA_POSITION_WORLD);
	v_color = COLOR.rgb;
}

void fragment() {
	ALBEDO = v_color * gain;
	ROUGHNESS = 1.0;
}
