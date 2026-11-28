// The egg's shell: a cold/warm/hot tint, frost that creeps up from the bottom, and a
// pale chalky look when too dry. Both follow the egg texture's own outline, so they
// still fit if egg.png is replaced.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0);
uniform float dry : hint_range(0.0, 1.0) = 0.0;
uniform vec4 chalk_color : source_color = vec4(0.95, 0.92, 0.89, 1.0);
uniform float frost : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D frost_tex : repeat_enable, filter_linear;
uniform vec4 frost_color : source_color = vec4(0.9, 0.96, 1.0, 1.0);
uniform float frost_tiling = 2.5;
uniform float frost_edge = 0.1;

void fragment() {
	vec4 base = COLOR;
	vec3 col = base.rgb * tint.rgb;

	float pattern = texture(frost_tex, UV * frost_tiling).r;
	float height = 1.0 - UV.y + (pattern - 0.5) * 0.3;  // 0 at the bottom, 1 at the top, ragged
	float front = frost * 1.3 - 0.15;                    // below 0 = no frost, above 1 = all frosted
	float f = 1.0 - smoothstep(front - frost_edge, front, height);
	f *= smoothstep(0.0, 0.25, frost);                   // fades in as well as creeping

	float lum = dot(base.rgb, vec3(0.299, 0.587, 0.114));
	float not_outline = smoothstep(0.25, 0.5, lum);     // keep the dark outline crisp
	f *= not_outline;

	// Too dry: colour and shine wash out into flat, slightly grainy chalk.
	vec3 chalk = chalk_color.rgb * mix(0.93, 1.0, pattern);
	col = mix(col, chalk, dry * not_outline);

	col = mix(col, frost_color.rgb, f * mix(0.55, 0.95, pattern));
	COLOR = vec4(col, base.a);
}
