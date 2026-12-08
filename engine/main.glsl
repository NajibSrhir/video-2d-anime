
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    fragColor = finish(shot(fragCoord, iTime, iTime * 24.0), fragCoord, SHOT_GRAIN, SHOT_VIGNETTE);
}
