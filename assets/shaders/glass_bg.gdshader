shader_type canvas_item;
// SITAR glass background: a calm slate-to-teal gradient with three large, very soft
// colour glows behind the frosted panels. Still (no motion). A little dither stops banding.

uniform vec4 top_left : source_color = vec4(0.094, 0.157, 0.196, 1.0);     // #182832 slate
uniform vec4 bottom_right : source_color = vec4(0.067, 0.157, 0.165, 1.0); // #11282A deep teal
uniform vec4 glow_a : source_color = vec4(0.247, 0.655, 0.639, 1.0);       // teal #3FA7A3
uniform vec4 glow_b : source_color = vec4(0.369, 0.608, 0.855, 1.0);       // calm blue #5E9BDA
uniform vec4 glow_c : source_color = vec4(0.949, 0.647, 0.255, 1.0);       // marigold #F2A541
uniform vec2 size = vec2(1920.0, 1080.0);

float glow(vec2 p, vec2 centre, float radius) {
	vec2 d = (p - centre) / radius;
	return exp(-dot(d, d) * 2.2);
}

void fragment() {
	vec2 p = UV * size / size.y;            // aspect-correct, height = 1
	float w = size.x / size.y;
	float t = clamp((UV.x * 0.45 + UV.y * 0.75) / 1.2, 0.0, 1.0);
	vec3 c = mix(top_left.rgb, bottom_right.rgb, t);
	c += glow_a.rgb * 0.16 * glow(p, vec2(0.12 * w, 0.18), 0.75);
	c += glow_b.rgb * 0.09 * glow(p, vec2(0.86 * w, 0.12), 0.6);
	c += glow_c.rgb * 0.06 * glow(p, vec2(0.78 * w, 0.95), 0.65);
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) / 255.0;
	COLOR = vec4(c, 1.0);
}
