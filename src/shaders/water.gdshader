shader_type spatial;
render_mode unshaded, cull_disabled;

// 页边小池塘 —— 手绘上色（unshaded）。
//
// 为什么不用受光：水面是一大块平面，方向光的阴影贴图在它身上会切出一圈
// 生硬的明暗边，近看像两个圆盘叠在一起。与其和阴影搏斗，不如按画师的
// 办法把明暗直接画进去：岸浅、心深、湿泥收边、两道宽高光。既没有瑕疵，
// 也正好是吉卜力那种平涂水色。

uniform vec3 deep_color : source_color = vec3(0.15, 0.36, 0.38);
uniform vec3 mid_color : source_color = vec3(0.24, 0.48, 0.49);
uniform vec3 shore_color : source_color = vec3(0.49, 0.70, 0.65);
uniform vec3 sand_color : source_color = vec3(0.62, 0.66, 0.50);
uniform float radius = 0.68;
uniform float phase = 0.0;
uniform float mud : hint_range(0.0, 1.0) = 0.0;   // 水质越差越浑
uniform float night : hint_range(0.0, 1.0) = 0.0; // 夜色：unshaded 不受灯，只能手动画暗
uniform float rain : hint_range(0.0, 1.0) = 0.0;  // 雨天：满湖的雨点涟漪

varying vec2 v_lpos;

// 雨点涟漪：把水面切成三层小格，每格里有一滴雨在"扩圈"。
// 每格的相位 / 节奏 / 位置都由格子哈希决定 —— 于是满湖都是不同步的圈，
// 不会出现"整片水面一起呼吸"那种假动画。
float rain_rings(vec2 p, float t) {
	float acc = 0.0;
	for (int i = 0; i < 3; i++) {
		float sc = 4.2 + float(i) * 3.9;
		vec2 g = p * sc;
		vec2 id = floor(g);
		vec2 f = fract(g) - vec2(0.5);
		float h = fract(sin(dot(id + vec2(float(i) * 7.31, float(i) * 3.17),
				vec2(12.9898, 78.233))) * 43758.5453);
		float h2 = fract(h * 17.13 + float(i) * 0.37);
		// 一滴雨的周期：2 秒上下（每格错开相位）
		float cyc = fract(t * (0.36 + h * 0.30) + h2);
		float rr = cyc * 0.46;                 // 圈从 0 扩到 0.46 格
		float ring = smoothstep(0.075, 0.0, abs(length(f) - rr));
		acc += ring * (1.0 - cyc) * (0.55 + 0.45 * h);   // 越扩越淡
	}
	return acc;
}

void vertex() {
	v_lpos = VERTEX.xz;
	float d = clamp(length(VERTEX.xz) / max(radius, 0.001), 0.0, 1.0);
	// 靠岸极轻微起伏，中心几乎不动（免得像果冻）
	float w = sin((VERTEX.x + VERTEX.z) * 4.5 + TIME * 0.80 + phase)
			+ sin((VERTEX.x - VERTEX.z) * 6.5 - TIME * 1.05 + phase);
	VERTEX.y += w * 0.0022 * d * d;
}

void fragment() {
	float d = clamp(length(v_lpos) / max(radius, 0.001), 0.0, 1.0);

	// 三段水色：心深 → 中段 → 岸浅
	vec3 col = mix(deep_color, mid_color, smoothstep(0.06, 0.55, d));
	col = mix(col, shore_color, smoothstep(0.52, 0.88, d));

	// 湿泥收边：最外一圈压成沙土色，和水面下的泥岸接上
	col = mix(col, sand_color, smoothstep(0.90, 1.0, d) * 0.85);

	// 岸边一道更深的"水线"——画师用来交代水有多深
	float waterline = smoothstep(0.62, 0.80, d) * (1.0 - smoothstep(0.80, 0.90, d));
	col = mix(col, deep_color * 0.86, waterline * 0.26);

	// 宽高光：像风吹过水面留下的一条亮带，不是闪点
	float a = sin(v_lpos.x * 5.0 + v_lpos.y * 2.0 + TIME * 0.42 + phase);
	float hl = smoothstep(0.45, 1.0, a);
	col = mix(col, vec3(0.86, 0.94, 0.90), hl * 0.13);

	// 天空倒影：固定从左上来的一条更亮的宽带，水就有了"上方"
	float sky = smoothstep(0.35, 0.0, abs(v_lpos.x + v_lpos.y * 0.35 + 0.16))
			* (1.0 - smoothstep(0.55, 0.95, d));
	col = mix(col, vec3(0.72, 0.87, 0.85), sky * 0.18);

	// 水质下降：水色往黄绿浑水走，高光也跟着弱下去
	col = mix(col, vec3(0.44, 0.47, 0.31), mud * 0.62);
	col = mix(col, vec3(0.50, 0.51, 0.36), smoothstep(0.55, 1.0, d) * mud * 0.45);

	// 雨天：整片压暗一点，再铺满雨点激起的圈
	if (rain > 0.001) {
		col = mix(col, col * vec3(0.86, 0.90, 0.95), rain * 0.45);
		// 0.62：让圈落在近岸一带也能看见（岸边上水浅，圈本来就小）
		float rr = rain_rings(v_lpos / max(radius, 0.001) * 2.6, TIME);
		rr = clamp(rr, 0.0, 1.6) * rain;
		// 圈的边上一线亮白（溅起的水），圈心弱一点
		col = mix(col, vec3(0.93, 0.97, 0.98), rr * 0.50);
		// 每一滴落点再补一个很淡的白点，读作"水花"
		float splash = smoothstep(0.06, 0.0, length(fract(v_lpos / max(radius, 0.001) * 9.0) - vec2(0.5)));
		col = mix(col, vec3(0.98, 1.0, 1.0), splash * rain * 0.10);
	}

	// 夜里整片压深、偏冷蓝 —— 水面是 unshaded 的，不手动画进去就会比
	// 周围的地亮一大截，看着像自己会发光
	col = mix(col, col * vec3(0.40, 0.50, 0.68), night);
	// 月光的一层薄高光
	col += vec3(0.06, 0.08, 0.12) * night * smoothstep(0.30, 0.95, d) * 0.5;

	ALBEDO = col;
}
