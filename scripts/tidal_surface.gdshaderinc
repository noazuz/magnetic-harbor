// The same moving contact-height function is used by the sea and dock.
float tidal_edge(float x, float seconds, float speed, float amplitude) {
    float a = (x - seconds * speed) * 0.071;
    float b = (x + seconds * speed * 0.42) * 0.137;
    return amplitude * (0.62 * sin(a) + 0.28 * sin(b+1.6));
}

// Wreckwater's sea field is supplied by the CPU BoatSeaMotion.field(time).
// Exact twin of BoatSeaMotion.height; the Brasswater function stays untouched.
float ocean_swell(float x, float seconds) {
    return 1.55*sin(x*.034-seconds*1.25)+.72*sin(x*.058-seconds*1.9+.8)+.24*sin(x*.115+seconds*2.3);
}

// Twin of BoatSeaMotion.sea_line, already in world coordinates.
float sea_line(float height, float lift) {
    return lift>0.0 ? 92.0-log(1.0+exp((lift-height)*1.4))/1.4 : 92.0+height;
}

float ocean_tidal_edge(float x, float seconds, float speed, float amplitude, vec4 wave) {
    // Heavy seas grow long rather than steep: past this height the short waves
    // hold back and the rollers take over. Wreckwater never gets there.
    float heavy = max(0.0,amplitude-3.4);
    float chop = amplitude-heavy;
    return chop * (
        .80 * wave.y * sin((x-seconds*speed*1.95-wave.x)*.057)
        + .43 * sin((x+seconds*speed*.88)*.131+1.6+wave.z))
        + (amplitude+heavy*.45) * (
        1.45 * sin((x-seconds*speed*1.45)*.013+wave.w)
        + .48 * sin((x-seconds*speed*1.7)*.031+3.1+wave.z*.4)
        + 1.55*sin(x*.034-seconds*1.25) * wave.y * .72)
        + chop * (.72*sin(x*.058-seconds*1.9+.8)+.24*sin(x*.115+seconds*2.3)) * wave.y * .72;
}
