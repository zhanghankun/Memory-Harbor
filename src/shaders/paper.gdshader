shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_back;

// 作文稿纸的纸面。
// 目的只有一个：别再像一块纯白的塑料板。
// 用三层程序化噪声叠出手造纸的质感 —— 细颗粒（纸浆）、大块不匀（厚薄）、
// 拉长的纤维（横竖各一层）。全部在着色器里算，不占贴图、不随缩放糊掉。

uniform vec3 base_color : source_color = vec3(0.969, 0.957, 0.914);
uniform vec3 warm_color : source_color = vec3(0.949, 0.937, 0.902);
uniform vec3 night_tint : source_color = vec3(0.46, 0.52, 0.64);
uniform float grain : hint_range(0.0, 0.3) = 0.13;
// 纸面必须留一点余量，顶到纯白之后颗粒就全被截掉了，只剩一张塑料板
uniform float level : hint_range(0.2, 1.0) = 0.66;
uniform float night : hint_range(0.0, 1.0) = 0.0;
// 这一刻的光色（清晨粉橘、正午近白、落日橙、夜里蓝）。
// 与 night 分开：黄昏的纸是暖的，可那时灯已经该亮了。
uniform vec3 time_tint : source_color = vec3(1.0, 1.0, 1.0);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;

	// 细颗粒：纸浆本身的粗粒
	float g1 = vnoise(uv * 380.0);
	float g2 = vnoise(uv * 860.0 + 17.3);
	// 大块不匀：手造纸的厚薄，透光看会一块深一块浅
	float m1 = vnoise(uv * 8.0);
	float m2 = vnoise(uv * 21.0 + 5.1);
	// 纤维：横竖各拉一层，比例拉得很开才像纤维而不是噪点
	float fib = vnoise(vec2(uv.x * 46.0, uv.y * 1100.0)) * 0.5
		+ vnoise(vec2(uv.x * 1100.0, uv.y * 46.0)) * 0.5;

	float t = (g1 - 0.5) * grain
		+ (g2 - 0.5) * grain * 0.55
		+ (m1 - 0.5) * 0.040
		+ (m2 - 0.5) * 0.018
		+ (fib - 0.5) * 0.048;

	// 厚的地方偏暖、薄的地方偏冷，像真的纸在光下的色差
	vec3 col = mix(base_color, warm_color, clamp(0.5 + t * 3.0, 0.0, 1.0));
	col *= 1.0 + t * 0.85;
	// 压一档亮度留出余量：纹理有了明暗才看得见（否则全被白场截平）
	col *= level;
	// 一天里的光色：先乘一层，再压夜蓝
	col *= time_tint;
	// 夜里压一层冷色（灯光由场景光照负责）
	col = mix(col, col * night_tint, night * 0.75);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
