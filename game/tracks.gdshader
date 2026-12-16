shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords;
// Tracks in the snow along a race's line (game/race.gd). Two kinds of strip, by `band`:
// - a groove a board wide: UV.x runs across it (0 to 1). Its walls are shaded, the pressed
//   snow in its bottom is a little lighter;
// - the band: a wide, soft line of snow scraped smooth and a little icy by the riders before
//   you, which reads from far off.
// UV.y runs along in metres. Both fade out with distance, and each vertex is pulled a little
// towards the camera so the strip never sinks into the snow.

uniform bool band = false;
uniform float strength : hint_range(0.0, 1.0) = 0.8;
uniform float fade_distance = 150.0;
uniform vec3 groove_color : source_color = vec3(0.5, 0.57, 0.72);
uniform vec3 pressed_color : source_color = vec3(0.82, 0.86, 0.94);
uniform vec3 band_color : source_color = vec3(0.74, 0.8, 0.9);

varying float cam_dist;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	vec3 to_cam = CAMERA_POSITION_WORLD - VERTEX;
	cam_dist = length(to_cam);
	VERTEX += to_cam / max(cam_dist, 0.001) * (0.04 + cam_dist * 0.004);
}

void fragment() {
	float u = abs(UV.x - 0.5); // 0 in the middle, 0.5 at the edges
	// Patchy along its length, where it was ridden harder or lighter.
	float along = UV.y / (band ? 9.0 : 3.0);
	float patch = mix(hash11(floor(along)), hash11(floor(along) + 1.0), smoothstep(0.0, 1.0, fract(along)));
	float fade = 1.0 - smoothstep(fade_distance * 0.6, fade_distance, cam_dist);
	if (band) {
		ALBEDO = band_color;
		ROUGHNESS = 0.55; // scraped smooth: a little sheen
		SPECULAR = 0.4;
		ALPHA = strength * 0.4 * (1.0 - smoothstep(0.15, 0.5, u)) * (0.6 + 0.4 * patch) * fade;
	} else {
		float edge = smoothstep(0.15, 0.4, u);
		float wall = 1.0 - smoothstep(0.38, 0.5, u);
		ALBEDO = mix(pressed_color, groove_color, edge);
		ROUGHNESS = mix(0.7, 0.9, edge);
		ALPHA = strength * wall * (0.55 + 0.45 * edge) * (0.7 + 0.3 * patch) * fade;
	}
}
