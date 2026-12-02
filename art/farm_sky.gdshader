shader_type canvas_item;
render_mode unshaded;

uniform float wind_seconds = 0.0;

void fragment() {
    vec4 original = texture(TEXTURE, UV);
    // Feather all four borders of the open sky, clear of trees and hills.
    float left = mix(0.36, 0.24, smoothstep(0.0, 0.12, UV.y));
    float sky = smoothstep(left, left + 0.05, UV.x)
        * (1.0 - smoothstep(0.86, 0.91, UV.x))
        * (1.0 - smoothstep(0.12, 0.15, UV.y));
    float phase = fract(wind_seconds / 75.0);
    float second = fract(phase + 0.5);
    float weight = abs(2.0 * phase - 1.0);
    vec2 travel = vec2(0.05, 0.0);
    vec4 first_clouds = texture(TEXTURE, UV - travel * phase);
    vec4 next_clouds = texture(TEXTURE, UV - travel * second);
    COLOR = mix(original, mix(first_clouds, next_clouds, weight), sky);
}
