// The same moving contact-height function is used by the sea and dock.
float tidal_edge(float x, float seconds, float speed, float amplitude) {
    float a = (x - seconds * speed) * 0.071;
    float b = (x + seconds * speed * 0.42) * 0.137;
    return amplitude * (0.62 * sin(a) + 0.28 * sin(b+1.6));
}

// Wreckwater's sea field is supplied by the CPU BoatSeaMotion.field(time).
// Exact twin of BoatSeaMotion.height; the Brasswater function stays untouched.
float ocean_tidal_edge(float x, float seconds, float speed, float amplitude, vec4 wave) {
    return amplitude * (
        .80 * wave.y * sin((x-seconds*speed*1.95-wave.x)*.057)
        + .43 * sin((x+seconds*speed*.88)*.131+1.6+wave.z)
        + 1.45 * sin((x-seconds*speed*1.45)*.013+wave.w)
        + .48 * sin((x-seconds*speed*1.7)*.031+3.1+wave.z*.4));
}
