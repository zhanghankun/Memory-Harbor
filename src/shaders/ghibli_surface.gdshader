shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_back;

// 吉卜力的"手绘表面"：大块水彩晕 + 细纸纹。
// 纯色平涂看起来像塑料模型，加上低频噪声之后才会有"这是画出来的"感觉。
//
// 颜色走顶点色（COLOR），所以全城共用一个材质实例，墙体与瓦片都够用。
// 噪声用世界坐标采样，因此同一个面在不同角度下纹理是稳的、不会游动。

uniform float grain : hint_range(0.0, 2.0) = 0.85;
uniform float blotch_scale : hint_range(0.5, 8.0) = 2.4;
uniform float paper_scale : hint_range(4.0, 60.0) = 22.0;

varying vec3 v_world;
varying vec3 v_normal_w;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// 三平面混合：用世界坐标按法线权重挑投影平面，避免没有 UV 时的拉伸
	vec3 n = abs(v_normal_w);
	n = n / (n.x + n.y + n.z + 0.0001);
	vec2 uv_yz = v_world.yz;
	vec2 uv_xz = v_world.xz;
	vec2 uv_xy = v_world.xy;

	// 低频水彩晕（大块颜色不均）
	float b = vnoise(uv_yz * blotch_scale) * n.x
		+ vnoise(uv_xz * blotch_scale) * n.y
		+ vnoise(uv_xy * blotch_scale) * n.z;

	// 细纸纹
	float p = vnoise(uv_yz * paper_scale) * n.x
		+ vnoise(uv_xz * paper_scale) * n.y
		+ vnoise(uv_xy * paper_scale) * n.z;

	// 竖向受光梯度 + 接地 AO：手绘上色总是自上而下渐变，
	// 而贴着纸面的那一段一定更暗（这是"压在地上"的关键）。
	// v0.4 把向上提亮改成不再超过 1.0，避免屋顶全部洗白。
	float grad = clamp(0.94 + v_world.y * 0.05, 0.94, 1.0);
	float ao = mix(0.78, 1.0, clamp(v_world.y * 0.80, 0.0, 1.0));

	float shade = 1.0 + ((b - 0.5) * 0.115 + (p - 0.5) * 0.052) * grain;
	vec3 col = COLOR.rgb * shade * grad * ao;

	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
