shader_type canvas_item;
render_mode unshaded;

uniform float half_index = 0.0;
uniform float wind_seconds = 0.0;

// Palette sampled from the twilight cottage reference, in Compatibility canvas RGB.
vec3 dusk_palette(vec3 c, vec2 uv) {
    float hi = max(c.r, max(c.g, c.b));
    float ink = smoothstep(0.025, 0.14, hi);
    float cool = smoothstep(0.005, 0.13, c.b - c.r);
    float violet = smoothstep(0.045, 0.19, c.r - c.g);
    float sky_band = 1.0 - smoothstep(0.18, 0.26, uv.y);
    vec3 cool_shift = mix(vec3(0.044, 0.018, 0.007),
                          vec3(0.061, 0.05, 0.081), sky_band);
    cool_shift = mix(cool_shift, vec3(-0.085, -0.016, -0.063), violet);
    float warm = smoothstep(0.025, 0.24, c.r - c.b);
    // Keep the orange tips of the upper canopy and amber lamp distinct from the ochre roof.
    float cottage = (1.0-smoothstep(0.16, 0.21, abs(uv.x-0.21))) *
                    smoothstep(0.14, 0.20, uv.y);
    float lamp = 1.0-smoothstep(0.025, 0.15, length((uv-vec2(0.437,0.308))*vec2(1.78,1.0)));
    vec3 warm_shift = vec3(-0.06, -0.067, 0.003);
    warm_shift += cottage * vec3(-0.22, -0.052, 0.115);
    float gain = smoothstep(0.05, 0.74, c.r);
    return clamp(c + ink * (cool * cool_shift + warm * gain * (1.0-lamp) * warm_shift), 0.0, 1.0);
}

void fragment() {
    vec2 farm_uv = vec2((UV.x+half_index)*0.5,UV.y);
    vec4 original = texture(TEXTURE, UV);
    // Feather all four borders of the open sky, clear of trees and hills.
    float left = mix(0.36, 0.24, smoothstep(0.0, 0.12, UV.y));
    float sky = smoothstep(left, left + 0.05, farm_uv.x)
        * (1.0 - smoothstep(0.86, 0.91, farm_uv.x))
        * (1.0 - smoothstep(0.12, 0.15, UV.y));
    float phase = fract(wind_seconds / 75.0);
    float second = fract(phase + 0.5);
    float weight = abs(2.0 * phase - 1.0);
    vec2 travel = vec2(0.1, 0.0);
    vec4 first_clouds = texture(TEXTURE, UV - travel * phase);
    vec4 next_clouds = texture(TEXTURE, UV - travel * second);
    vec4 painted = mix(original, mix(first_clouds, next_clouds, weight), sky);
    COLOR = vec4(dusk_palette(painted.rgb, farm_uv), painted.a);
}
