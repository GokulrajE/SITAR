// Neuro gym welcome: soft blur for the station cards further back in the ring.
shader_type canvas_item;

uniform float blur = 0.0;   // radius in pixels of the station picture

void fragment() {
	if (blur < 0.05) {
		COLOR = texture(TEXTURE, UV) * COLOR;
	} else {
		vec2 d = TEXTURE_PIXEL_SIZE * blur;
		vec4 sum = vec4(0.0);
		for (int x = -2; x <= 2; x++) {
			for (int y = -2; y <= 2; y++) {
				sum += texture(TEXTURE, UV + vec2(float(x), float(y)) * d * 0.5);
			}
		}
		COLOR = sum / 25.0 * COLOR;
	}
}
