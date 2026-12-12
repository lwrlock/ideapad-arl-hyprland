precision highp float;
varying vec2 v_texcoord;
uniform sampler2D tex;

void main() {
    vec4 pix = texture2D(tex, v_texcoord);
    vec3 c = pix.rgb;

    // Clean OLED black floor (0.012): kills gray haze while keeping translucent glass intact
    c = max(c - vec3(0.012), vec3(0.0)) / 0.988;

    // Subtle OLED S-curve micro-contrast for deeper blacks & punchier colors
    c = mix(c, c * c * (3.0 - 2.0 * c), 0.16);

    // Rich OLED perceptual vibrance (+14% in midtones, protected in shadows & highlights)
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float satBoost = 1.0 + 0.14 * smoothstep(0.04, 0.22, luma) * (1.0 - smoothstep(0.55, 0.92, luma));
    c = clamp(mix(vec3(luma), c, satBoost), 0.0, 1.0);

    // Strong anti-glare warm matte roll-off: stops blinding white (#FFFFFF -> ~#C2BDB5)
    vec3 knee = smoothstep(vec3(0.50), vec3(1.0), c);
    c = mix(c, c * vec3(0.75, 0.73, 0.70) + vec3(0.012), knee);

    gl_FragColor = vec4(clamp(c, 0.0, 1.0), pix.a);
}
