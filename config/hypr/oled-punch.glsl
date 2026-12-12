precision highp float;
varying vec2 v_texcoord;
uniform sampler2D tex;

void main() {
    vec4 pix = texture2D(tex, v_texcoord);
    vec3 c = pix.rgb;

    // Snap only faint dark-gray compression noise cleanly to 0.000 OLED off
    // (preserves translucent dark glass in Kitty and desktop widgets)
    c = max(c - vec3(0.004), vec3(0.0)) / 0.996;

    // Natural OLED perceptual vibrance (+7%, protecting shadows & highlights)
    float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float satBoost = 1.0 + 0.07 * smoothstep(0.04, 0.24, luma) * (1.0 - smoothstep(0.62, 0.96, luma));
    c = clamp(mix(vec3(luma), c, satBoost), 0.0, 1.0);

    // Eye-comfort warm matte roll-off: eliminates harsh blue-white glare on OLED
    vec3 knee = smoothstep(vec3(0.62), vec3(1.0), c);
    c = mix(c, c * vec3(0.81, 0.79, 0.755) + vec3(0.015), knee);

    gl_FragColor = vec4(clamp(c, 0.0, 1.0), pix.a);
}
