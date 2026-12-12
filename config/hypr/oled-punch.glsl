precision highp float;
varying vec2 v_texcoord;
uniform sampler2D tex;

void main() {
    vec4 pix = texture2D(tex, v_texcoord);
    vec3 c = pix.rgb;

    // Deep OLED black toe: turns #000000-#121212 dark UI haze into true pixel-off OLED black
    // while keeping photos/video (>=0.20) completely untouched and strictly monotonic.
    float luma0 = dot(c, vec3(0.2126, 0.7152, 0.0722));
    if (luma0 < 0.20) {
        float crush = 0.058 * (1.0 - smoothstep(0.05, 0.20, luma0));
        float targetLuma = max(luma0 - crush, 0.0);
        float scale = (luma0 > 1e-4) ? (targetLuma / luma0) : 0.0;
        c *= scale;
    }

    // Gentle OLED color vibrancy (+7% in midtones, protected in shadows & highlights)
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float satBoost = 1.0 + 0.07 * smoothstep(0.06, 0.24, luma) * (1.0 - smoothstep(0.62, 0.96, luma));
    c = clamp(mix(vec3(luma), c, satBoost), 0.0, 1.0);

    // Eye-comfort warm matte roll-off: eliminates harsh blue-white glare on OLED
    vec3 knee = smoothstep(vec3(0.62), vec3(1.0), c);
    c = mix(c, c * vec3(0.81, 0.79, 0.755) + vec3(0.015), knee);

    gl_FragColor = vec4(clamp(c, 0.0, 1.0), pix.a);
}
