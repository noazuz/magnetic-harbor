void sample_swell(vec2 pixel, float depth, float swell_time, out float lane, out float cross_sea, out float shelter, out float phase) {
	lane = 35.0 * log(1.0 + depth * 4.1);
	cross_sea = sin(pixel.x * 0.021 - swell_time * 0.52 + lane * 0.15);
	// Swells flatten and turn along the sheltered waterline beneath the pier.
	shelter = (1.0 - smoothstep(140.0, 270.0, pixel.x))
		* (1.0 - smoothstep(4.0, 33.0, abs(pixel.y - 44.0)));
	phase = lane + pixel.x * 0.032 + 1.75 * cross_sea - swell_time * 1.12;
	phase += shelter * (0.026 * (150.0 - pixel.x) - 0.85 * cross_sea);
}

// One moving waterline in menu-water pixels for the sea and each pier pile.
float quay_surface_height(float local_swell, float local_cross, float tide_travel) {
	return 40.0 + tide_travel * local_swell + local_cross;
}
