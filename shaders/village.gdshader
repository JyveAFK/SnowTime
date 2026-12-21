shader_type spatial;

#include "res://shaders/window_light.gdshaderinc"

// The race village: plain vertex colours by day, windows and clock faces lit at night.

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = vec3(0.0);
	window_light(COLOR.a, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, ALBEDO, EMISSION);
	ROUGHNESS = 0.85;
}
