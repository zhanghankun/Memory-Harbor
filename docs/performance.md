# 性能体检与「卡顿」排查记录（2026-12-21）

用户原话：「整个游戏有卡顿，不流畅。」

这一轮没有靠猜，先做了一个**可复现的体检参数**，量出数字，再改，再用同一把尺子量一遍。

## 1. 尺子：`--perftest=N`

```bash
godot --path src -- --demo --nocele --perftest=6
```

实现：`main.gd::_perftest()`。热身 2.5 秒（首帧建城、着色器编译、音乐起播），之后连续采样 N 秒的
`RenderingServer.frame_post_draw` 帧间隔，排序后打印：

```
PERFTEST frames=137 secs=6.0 avg_fps=22.7 avg_ms=44.08 p50=42.01 p95=47.71 p99=57.43 worst=216.3 over33ms=135 script_ms=97.47 msaa=2 win=(720, 1080)
PERFINFO draws=2341 prims=2882229 objects=2411 vmem=86MB
```

- `p50/p95/p99/worst`：帧间隔分位数（ms）；`over33ms`：超过 33.4ms（< 30fps）的帧数；
- `draws / prims / objects`：这一帧的绘制调用数、提交图元数、渲染对象数 —— **这三个数不受机器忙闲影响，才是合批前后最可靠的对比指标**；
- `msaa`：3D 子视口（`Scene3D`）的抗锯齿倍数（0 = 关，2 = 4x）。
- `script_ms / proc` 来自 `Performance.TIME_PROCESS`，在这个 Godot 版本的 gl_compatibility 下读数不稳定（曾出现每帧 > 帧间隔的值），**不作为判断依据**。
- 注意：`--perftest` 必须开真窗口（headless 没有渲染，只有脚本时间）。

## 2. 量出来的凶手：draw calls 7000+

`PERFINFO draws≈7025`。用临时探针按组统计，绝大部分在城镇：

| 组 | 网格节点 | 三角形 |
| --- | --- | --- |
| Town（每栋 `Block_*`） | 3520 | 约 123 万 |
| 其余（装饰、居民、飞艇、天空等） | 数百 | — |

原因很朴素：`TownMesher` 把一栋楼拆成**每个小件一个 `MeshInstance3D`** —— 一扇窗、一根木筋、一个花箱、一块百叶各一个节点各一个 draw call。一栋三层楼几百个节点，几十栋楼就是几千个 draw call。

## 3. 改法：按块静态合批 `TownMesher._merge_block(root)`

`build()` 里每栋楼建完（普通建筑与学校各一处）调一次 `_merge_block(node)`：

1. 递归收集 `root` 下符合条件的 `MeshInstance3D`：
   - 叶子节点（没有子节点）、`visible`、`get_script() == null`；
   - 没有 `no_merge` meta；名字不以 `SNOW_` 开头（雪层由 `--weather=snow` 单独控制显隐）；
   - `mesh` 是 `ArrayMesh` 或 `PrimitiveMesh`；
   - **`material_override != null`**：合批后一个网格只能带一种材质，所以只合"已经指定了覆盖材质"的；
   - `transparency <= 0`：透明物体（光晕、玻璃）不合，避免排序错乱。
2. 按 `材质 instance_id|cast_shadow` 分桶；桶内用 `SurfaceTool.append_from(mesh, surface, 累积变换)` 叠加，`commit()` 成一个新的 `MeshInstance3D`（名 `Merged`）挂回块根，再 `free()` 原节点。
3. 关键验证：`GhibliStyle` 的 `surface_material` 是 ShaderMaterial，**颜色读的是顶点色**。SurfaceTool 追加 `PrimitiveMesh`（球 / 盒 / 圆柱 / 四边面）时会把网格自带的顶点色一起带过来，所以彩色小件合批后颜色不变（用同一机位 A/B 图逐像素比对过：差异只来自水面波纹相位与阴影时刻）。
4. 例外：学校窗光晕 `halo` 打了 `no_merge`，因为 `set_school_lights()` 要单独开关它的亮度。

| 指标 | 优化前 | 优化后 |
| --- | --- | --- |
| 总 draw calls | 约 7025 | 约 2300 ~ 2400 |
| Town 组网格节点 | 3520 | 983 |
| prims / frame | 约 240 万 | 约 290 万（合批后提交的图元反而更完整：以前部分被裁剪掉） |

## 4. 其它几处

| 改动 | 位置 | 说明 |
| --- | --- | --- |
| 阴影贴图 4096 → 2048（mobile 1024） | `project.godot` `[rendering]` | `lights_and_shadows/directional_shadow/size`；纸面风格里阴影很淡，肉眼几乎无差 |
| 太阳阴影最大距离 96 → 48 | `main.gd::_build_sun` | 只保近处投影，远处的树影本来就看不清 |
| 圣诞灯扫描节流 | `main.gd::_tick_xmas` | `_xmas_refresh()` 从每帧改成 0.5 秒一次（`_xmas_scan_t`）；灯珠闪烁 `_xmas_blink_beacons()` 仍每帧 |
| 行人位置复用数组 | `main.gd::_ped_positions` | 每帧少建一个临时数组（`_peds_buf`） |
| 每日小事截图写盘放后台 | `main.gd::_snap_daily` | PNG 写盘移到 `Thread`（`_daily_save_worker` → `call_deferred("_snap_daily_done", …)`），写完检查 `kind/got` 没变再写回 `daily["shot"]` |

没改的：桌面版 3D 子视口仍是 MSAA 4x（手机与网页早在 `_build_viewport()` 里整块关掉）。实测在本机把桌面 MSAA 也关掉，帧率没有变化（22.7 → 22.6 fps），说明瓶颈不在它，保留画质。

## 5. 怎么读这组帧率数字（重要）

这台开发机是 Intel 核显 + 共享虚拟显示，测的时候 CPU 还被别的进程占着 30~50%。同一份代码，
前后两次测能差 2 倍；曾经出现过「合批版」只剩 21.7 fps、而当时关掉合批的旧版反而 12.9 fps 的一次同环境对照，也出现过合批后 48~54 fps 的干净环境读数。

所以结论只认两件事：

1. **`draws` 从 7025 降到约 2300**（以及 Town 网格 3520 → 983）—— 确定、可复现、与机器忙闲无关；
2. **同环境 A/B**：同一时段同一台机器，`--nomerge`（现已移除）12.9 fps / 7025 draws vs 合批 21.7 fps / 2363 draws。

真实设备上的流畅度（尤其是中低端 Android）仍建议以真机为准再确认一次；如果还有卡顿，下一步可做的是把 `GhibliStyle` 按颜色缓存的数百种材质继续并成少量调色板材质（同色族合批到同一个桶里），或者给低端机加一个「省电模式」（关 MSAA、缩阴影、减粒子）。
