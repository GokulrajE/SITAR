shader_type canvas_item;
// The chase-view floor: one ground tile laid out in perspective from the horizon to
// the bottom of the screen. The rect covers the screen from `horizon` down.

uniform sampler2D ground : repeat_enable, filter_linear_mipmap;
uniform vec2 screen = vec2(1920.0, 1080.0);
uniform float horizon = 500.0;     // screen y of the horizon
uniform float focal = 700.0;       // px per world unit at distance 1
uniform float cam_h = 1.0;         // camera height
uniform float cam_x = 0.0;         // camera side position (world units)
uniform float scroll = 0.0;        // distance travelled (world units)
uniform float tile = 2.2;          // world units per ground tile
uniform float road_half = 2.4;     // half the road width; beyond it is the verge
uniform bool road_edges = true;
uniform float curve_amp = 0.0;     // how far the road winds left and right
uniform float curve_len = 40.0;    // distance of one full wind

// Road centre at distance s along the road (the same formula as chase_view.gd).
float road_x(float s) {
	float k = 6.2831853 / curve_len;
	return curve_amp * (sin(s * k) + 0.45 * sin(s * k * 2.13 + 1.3));
}
uniform vec4 verge : source_color = vec4(0.45, 0.62, 0.25, 1.0);
uniform vec4 haze : source_color = vec4(0.76, 0.80, 0.66, 1.0);
uniform float haze_from = 9.0;
uniform float haze_to = 34.0;

void fragment() {
	float py = horizon + UV.y * (screen.y - horizon);
	float dy = max(py - horizon, 0.75);
	float z = focal * cam_h / dy;
	float x = (UV.x * screen.x - screen.x * 0.5) * z / focal + cam_x;
	vec4 c = texture(ground, vec2(x, z + scroll) / tile);
	// The verge: the same stones, overgrown, then grass.
	float side = abs(x - road_x(z + scroll)) - road_half;
	float grass = smoothstep(-0.05, 0.25, side);
	vec3 overgrown = mix(c.rgb, verge.rgb * (0.7 + 0.6 * dot(c.rgb, vec3(0.33))), 0.75);
	if (road_edges) {
		c.rgb = mix(c.rgb, overgrown, grass);
		c.rgb *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.06, abs(side)));
	}
	// Far ground fades into the horizon picture.
	c.rgb = mix(c.rgb, haze.rgb, smoothstep(haze_from, haze_to, z) * 0.85);
	c.a = smoothstep(0.0, 18.0, py - horizon);
	// Keep the node's tint (dusk, sunset).
	COLOR *= c;
}
