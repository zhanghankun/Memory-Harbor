shader_type canvas_item;
render_mode unshaded;

// 移轴（tilt-shift）微缩后处理：
// 画面的中间一条横带保持锐利，越往上下越模糊 —— 这是"口袋沙盘 / 模型摄影"
// 最强的单一视觉线索。再叠一层轻微提饱和和暗角。
//
// 注：gl_compatibility 渲染器不支持 Environment 的 DOF，所以这里用
// SubViewport 渲染 3D + 全屏 shader 手工做。

uniform sampler2D src : filter_linear, repeat_disable;
uniform float focus_y : hint_range(0.0, 1.0) = 0.46;
uniform float focus_h : hint_range(0.0, 0.6) = 0.12;
uniform float falloff : hint_range(0.05, 0.8) = 0.28;
uniform float blur_strength : hint_range(0.0, 1.0) = 0.62;
uniform float vignette : hint_range(0.0, 0.8) = 0.26;
uniform float saturation : hint_range(0.0, 2.0) = 1.09;
// 一天里的整体染色：只在最后叠一层，让"清晨的粉、正午的白、落日的橙、
// 夜里的蓝"是整张画面的，而不只是光照的。
uniform vec3 grade_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float grade_mix : hint_range(0.0, 0.6) = 0.0;

void fragment() {
	vec2 uv = UV;

	// 到清晰带的距离 → 模糊量（平方衰减，过渡更自然）
	float d = abs(uv.y - focus_y);
	float amt = clamp((d - focus_h) / falloff, 0.0, 1.0);
	amt = amt * amt;

	vec3 col;
	if (amt < 0.004) {
		col = texture(src, uv).rgb;
	} else {
		float r = amt * blur_strength * 0.0165;
		// 16 采样圆盘（8 方向 × 2 圈），够平滑又不太贵
		col = texture(src, uv).rgb * 0.196;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 o = vec2(cos(a), sin(a)) * r;
			col += texture(src, uv + o).rgb * 0.055;
			col += texture(src, uv + o * 1.9).rgb * 0.045;
		}
	}

	// 饱和度：模型摄影通常比实景更艳
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(l), col, saturation);

	// 一天里的整体染色：用正片叠底而不是直接混色，
	// 暗部不会被提亮，亮部才吃到那一层暖/冷
	col = mix(col, col * grade_tint, grade_mix);

	// 暗角
	float vd = distance(uv, vec2(0.5, 0.5)) * 1.16;
	col *= 1.0 - smoothstep(0.50, 1.02, vd) * vignette;

	COLOR = vec4(col, 1.0);
}
