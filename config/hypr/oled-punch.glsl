precision highp float;
varying vec2 v_texcoord;
uniform sampler2D tex;

void main() {
    vec4 pix = texture2D(tex, v_texcoord);
    vec3 c = pix.rgb;

    // Clean OLED black floor (0.010): snaps near-black noise to pixel-off 0.000
    // while keeping translucent glass (Kitty / desktop widgets) fluid.
    c = max(c - vec3(0.010), vec3(0.0)) / 0.990;

    // Adaptive OLED contrast: stronger shadow punch where blacks meet midtones,
    // smoother linear transitions in upper gradients so there is zero banding.
    float luma0 = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float contrastWeight = 0.28 * (1.0 - 0.55 * smoothstep(0.35, 0.85, luma0));
    c = mix(c, c * c * (3.0 - 2.0 * c), contrastWeight);

    // Rich OLED color vibrancy (+30% pop, smooth ramp protecting shadows & bright whites)
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float satBoost = 1.0 + 0.30 * smoothstep(0.03, 0.14, luma) * (1.0 - smoothstep(0.70, 0.96, luma));
    c = clamp(mix(vec3(luma), c, satBoost), 0.0, 1.0);

    // Pure neutral anti-glare highlight roll-off (crisp, zero yellow tint)
    vec3 knee = smoothstep(vec3(0.60), vec3(1.0), c);
    c = mix(c, c * vec3(0.86, 0.86, 0.86) + vec3(0.01), knee);

    gl_FragColor = vec4(clamp(c, 0.0, 1.0), pix.a);
}
