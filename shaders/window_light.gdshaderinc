// Lit windows, for any material with vertex colours (from Downhill Surf's toon shader).
// 0 by day, 1 at night (Main sets it): windows (vertex alpha about 0.5) light up, most of them.
global uniform float night_lights;

void window_light(float alpha, vec3 world_pos, inout vec3 albedo_io, inout vec3 emission_io) {
	if (night_lights > 0.0 && alpha > 0.3 && alpha < 0.7) {
		vec3 cell = floor(world_pos / 2.2);
		float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float on = step(0.3, h) * smoothstep(0.0, 0.6, night_lights);
		vec3 warm = mix(vec3(1.0, 0.72, 0.38), vec3(1.0, 0.85, 0.6), h);
		emission_io += warm * on * 1.6;
		albedo_io = mix(albedo_io, warm * 0.6, on);
	}
}
