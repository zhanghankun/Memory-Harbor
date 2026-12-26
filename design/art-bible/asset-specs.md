# 《Memory Harbor》阶段一 WFC 部件 · 逐资产规格 + AI 生成提示词

> 版本：v0.1 · 阶段一（最小集 9 件 + 全量 10 类扩展件）
> 作者：林绘澄（美术总监）
> 对齐文档：`design/art-bible/art-bible.md`（v0.2 视觉身份）、`design/concept/game-concept.md`（§4/§5 WFC 部件与 socket）
> 引擎：Godot 4.7.2 · 等距 2:1 · 低多边形 + 手绘蜡笔/水彩贴图 · 低饱和马卡龙治愈风

---

## 0. 总则（本文件的通用约定，先读这段再往下）

### 0.1 坐标系与单位

| 项 | 约定 | 说明 |
|---|---|---|
| 投影 | 2:1 等距（diamond/isometric） | 正交投影，禁用透视 |
| 地面瓦片 | 菱形，包围盒 **128 × 64 px**（@1x） | 工作贴图 **256 × 128 px**（@2x） |
| 瓦片斜边长度 | ≈ 71.6 px（@1x） | 一条墙 = 一条瓦片边 |
| 层高 | **1 层 ≈ 32 px**（@1x 视觉垂直高度） | 多层建筑按整数倍叠加 |
| 出血边 | **2 px** | 避免菱形边缘采样出黑/白边 |
| 贴图工作尺寸 | 地面件 256×128；竖向件 128×128 或 256×256 | 均为 2 的幂，GPU 友好 |

> 所有下文「尺寸」均为 **@1x 参考值**，美术交付贴图按 **@2x** 绘制；工程师装配时可整体等比缩放，但**相对比例（层高 32 / 瓦片 128×64 / 墙厚约 10–12）必须保持不变**，否则 WFC 邻接会错位。

### 0.2 心情色落地模型（渲染权威 = 三调色板）

心情色不直接烧进贴图，而是**引擎内 tint（modulate）**实现，保证「同文本 → 同色」且同一贴图可复用于 7 档心情：

- **两类材质域：**
  - **`fixed`（固定中性色）**：墙面米黄/白、木质、烟囱石、草地、石板等。贴图烧成最终色，**不做 tint**。对应心情变化时保持不变，让心情色聚焦在「屋顶 + 点缀」上（对齐 art-bible §2.3 映射规则）。
  - **`tint`（心情染色）**：屋顶、门窗点缀、烟囱帽、装饰小物等。贴图烧成 **「中性近白 + 明暗灰阶」**（只保留明度信息，不带上色相），引擎用 `modulate = 心情主色` 染色。

- **三调（主/浅/深）如何自动得到：**
  - tint 贴图 = 白底 + 受光面更亮（≈浅）+ 阴影/描边更暗（≈深）的**灰阶值**。
  - `modulate` 乘主色后 → 亮部自然趋近「浅色」，暗部自然趋近「深色」，一次 tint 得到三调观感。
  - 若需**精确命中**三调 HEX（如做分享图/色盲校验），用一段极简 3 色 ramp shader（输入主/浅/深三色，按贴图亮度 L 做三段 lerp），MVP 可先用 modulate 近似、后续再替换。

- **心情主色 → 屋顶主色**；辅助情绪主色 → 门窗/装饰点缀色（低权重）；无辅助情绪 → 该档中性点缀色。具体色值见 art-bible §2.3。

### 0.3 socket 边约束词汇表（供工程师装配）

> socket 是「瓦片连接面」的类型名。每个瓦片声明自己有哪些 socket，WFC/装配器按**同名配对**决定邻接合法性。

| socket 名 | 含义 | 常见出现于 |
|---|---|---|
| `empty` | 空/天空（无需匹配） | 所有朝外顶端 |
| `ground` | 地面/世界底 | 地基底、庭院地块底 |
| `found-top` / `found-bottom` | 地基上/下面 | 地基 |
| `wall-top` / `wall-bottom` | 墙顶/墙底 | 墙体 |
| `wall-front` | 墙外立面（可挂门窗） | 墙体 |
| `wall-side` | 墙侧端（接相邻墙/转角） | 墙体、转角墙 |
| `roof-bottom` / `roof-top` | 屋顶下/上 | 屋顶 |
| `door-back` / `door-front` | 门背（嵌墙）/门外 | 门 |
| `window-back` | 窗背（嵌墙） | 窗 |
| `chim-bottom` / `chim-top` | 烟囱下/上 | 烟囱 |
| `ground-edge` | 庭院地块四边 | 草地院、石板院 |

**合法配对（硬约束）：**

| 左 socket | ↔ | 右 socket |
|---|---|---|
| `wall-bottom` | ↔ | `found-top` / `wall-top`（下层墙顶） |
| `wall-top` | ↔ | `roof-bottom` / `wall-bottom`（上层墙底） |
| `wall-front` | ↔ | `door-back` / `window-back` / `empty` |
| `wall-side` | ↔ | `wall-side`（直墙互接 / 转角墙两端） |
| `roof-bottom` | ↔ | `wall-top` |
| `roof-top` | ↔ | `chim-bottom` / `empty` |
| `found-bottom` | ↔ | `ground` / `ground-top`（庭院地块） |
| `ground-edge` | ↔ | `ground-edge`（庭院地块间）/ `found-bottom` |
| `chim-top` | ↔ | `empty`（烟 VFX 挂点） |

### 0.4 面数预算与贴图规范

- 单栋房屋（含地基+墙+屋顶+门窗+烟囱）三角面 **≤ 800 tri**；移动端友好，见 art-bible §4.2。
- 贴图风格统一：**平涂为主 + 克制描边 + 纸纹噪点 4–8% + 水彩边缘 5–10px 柔晕**（art-bible §3）。
- 描边颜色：比底色深 30–40% 的同色系软褐，线宽 1.5–2.5px（@128px 基准），刻意轻微抖动/断笔，不追求闭合。
- 透明背景、无落地阴影（阴影由引擎柔光方向光统一生成，贴图不带）。

### 0.5 文件命名约定（全英文，snake_case）

格式：`{cat}_{subtype}_{footprint|height}.png`

类别前缀：`fnd`(地基) `wal`(墙) `rof`(屋顶) `dor`(门) `win`(窗) `chm`(烟囱) `bal`(阳台) `crd`(庭院) `anx`(侧屋) `dec`(装饰)

例：`rof_gable_1x1.png`、`wal_straight_1f.png`、`win_round.png`、`crd_grass_1x1.png`

---

## 1. 阶段一 P0 最小集 9 件 · 逐件规格

> 这 9 件即可跑通「文字 → 心情色 → 房子生成」最小闭环（art-bible §5.3）。每件给：资产名 / 用途 / 几何 / 尺寸 / 材质 / socket / 颜色叠加 / AI 提示词。

---

### 1.1 山墙屋顶 `rof_gable_1x1`（Roof · 心情 tint 主件）

- **资产名**：山墙屋顶 Gable Roof
- **用途**：覆盖墙体顶部，构成房屋主体屋顶；两端为三角山墙、双坡面。所有档位必有（屋顶是心情色的主承载面）。
- **几何**（低多边形）：一个**三棱柱**（双坡面 + 两端三角山墙面）为主体；屋檐（eave）沿坡底**略外挑 6–8px** 的薄边；屋脊可加一条 2px 圆角脊线。不做瓦片建模，瓦片用贴图表达。
- **尺寸**（@1x）：覆盖 **1×1 墙顶**（沿墙边 2 条 × 斜边 ≈ 71.6px）；屋脊高 ≈ **40–44px**（自墙顶起）；坡度 **≈35°**；檐口外挑 8px。
- **材质**：**`tint`**（心情主色）。灰阶贴图 = 白底瓦片排线 + 受光坡面更亮 + 背光坡面更暗 + 深灰描边/瓦缝；瓦片笔触方向**沿坡面斜向**统一；叠加纸纹噪点。
- **socket**：`roof-bottom`（下，接墙顶）×2 坡；`roof-top`（上，接烟囱或空）；两端山墙面 `empty`（阶段二可挂风向标/装饰）。
- **颜色叠加**：`modulate = 心情主色`；中性占位色 = 屋顶红 `#C9745A`（非 tint 参考，正式运行时被心情色覆盖）。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly gable roof (triangular prism with two sloped faces and two gable triangle ends), hand-painted crayon and watercolor texture, painted in neutral near-white / light gray monochrome value-only (no color hue, will be tinted in game engine), soft baked shading with subtle darker roof tile linework, gentle wobbly ink outline, fine paper grain noise, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.2 直墙 `wal_straight_1f`（Wall · fixed 中性墙面）

- **资产名**：直墙 Straight Wall（空墙版，带窗/带门版为变体）
- **用途**：单段直线外墙，构成一层/二层墙身；空墙可直接用，带窗/带门墙通过「墙 + 窗/门」分件拼接（窗/门作为附挂件，见 1.4–1.6）。
- **几何**：**圆角长方体**（box），墙脚略收窄；面数 ≤ 150 tri。窗洞/门洞**不做**在直墙模型里（MVP 用分件挂接，避免为每种窗/门各做一版墙）。
- **尺寸**：墙长 = 1 条瓦片边 ≈ 71.6px；墙高 = **32px（1 层）**；墙厚 ≈ **10–12px**。
- **材质**：**`fixed`** 墙面米黄 `#F1E6CF` 平涂 + 底部轻阴影 + 顶部/边缘极淡高光 `#F7F0E2` + 稀疏噪点；描边软褐 `#7A5C44`。
- **socket**：`wall-top`（上）、`wall-bottom`（下）、`wall-front`（外立面，可挂窗/门/空）、`wall-side` ×2（两端，接相邻直墙或转角墙）。
- **颜色叠加**：不随心情变色（保持中性暖墙）。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly straight wall segment (chunky rounded box), warm cream plaster color #F1E6CF with soft darker shading at the bottom and a faint #F7F0E2 highlight at top, sparse crayon paper grain, gentle wobbly soft-brown ink outline #7A5C44, hand-painted watercolor and crayon texture, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.3 转角墙 `wal_corner_1f`（Wall · fixed 中性墙面）

- **资产名**：转角墙 Corner Wall
- **用途**：L 形转角，房屋两相邻外墙的拐角处；让房子有体积转折与「外立面的两个朝向」。
- **几何**：**L 形盒体**（两段垂直墙在拐角一次成型），拐角外沿做圆角倒角；面数 ≤ 250 tri。
- **尺寸**：两段各 1 条瓦片边长 ≈ 71.6px；墙高 32px；厚 10–12px；拐角外侧圆角半径 ≈ 6px。
- **材质**：同直墙 `fixed` 米黄墙面。
- **socket**：`wall-top`（上）、`wall-bottom`（下）、两个开放端 `wall-side`（接直墙 `wall-side`）、两个外侧 `wall-front`（可挂窗/门/空）。
- **颜色叠加**：不随心情变色。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly L-shaped corner wall segment (two perpendicular rounded box walls joined at a rounded corner), warm cream plaster color #F1E6CF with soft bottom shading and faint top highlight #F7F0E2, sparse crayon paper grain, gentle wobbly soft-brown ink outline #7A5C44, hand-painted watercolor and crayon texture, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.4 门 `dor_arch_1f`（Door · fixed 木质 + tint 点缀）

- **资产名**：拱门 Arch Door（阶段一用拱形单门，圆润童话感）
- **用途**：一层入口，**朝外**（朝街/朝庭院）；仅一层出现，硬约束「门只能在一层、朝外」。
- **几何**：**拱形门板**（矩形 + 顶部半圆）+ 门框（trim wood）+ 门槛/小门阶；低多边形 ≤ 120 tri。
- **尺寸**：门洞高 ≈ **24–26px**（约 0.8 层高），宽 ≈ **12–16px**；门框外沿 +2px；门阶外挑 3px。
- **材质**：门板 `fixed` 木质 `#A97A5B` + 深木纹 `#8A6248` 短横笔触 + 描边 `#7A5C44`；**门环/把手 `tint`**（辅助情绪点缀色，近白灰阶贴图）。
- **socket**：`door-back`（背，嵌 `wall-front` 门洞）、`door-front`（外，朝街/庭院）、`door-bottom`（下，接地基/地面）。
- **颜色叠加**：门板木色固定；门环/把手用 `modulate = 辅助情绪主色`（无辅助情绪时用该档中性点缀色）。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly arched wooden front door with rounded frame and a small stone step, warm wood #A97A5B door panel with darker #8A6248 grain strokes, door ring/knob painted in neutral near-white (value-only, tintable accent), gentle wobbly soft-brown ink outline #7A5C44, hand-painted crayon and watercolor texture, chunky rounded low-poly, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.5 方窗 `win_square`（Window · fixed 木框 + 可亮灯玻璃）

- **资产名**：方窗 Square Window
- **用途**：方形窗，嵌于墙面（`wall-front`）；落成动画中「圆窗亮灯」是核心情绪点，方窗为常规窗。
- **几何**：**方形窗框 + 十字窗棂 + 内凹玻璃面**；≤ 100 tri。
- **尺寸**：窗洞 ≈ **14×14px**，窗框宽 ≈ 2px；内凹 1px。
- **材质**：窗框 `fixed` 木质 `#A97A5B`；玻璃 `fixed` 半透明淡蓝（白天）→ 亮灯时切换为 emissive 暖黄 `#F7E8A8`；描边 `#7A5C44`；窗棂可用 `tint` 点缀色。
- **socket**：`window-back`（背，嵌 `wall-front`）；朝外为正面（`empty`/装饰）。
- **颜色叠加**：木框固定；玻璃亮灯色固定暖黄（不被心情覆盖，保证「窗内一盏暖灯」的治愈符号统一）。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly square window with a wooden frame and cross muntin, warm wood #A97A5B frame, soft translucent pale-blue glass, faint #F7E8A8 warm glow hint, gentle wobbly soft-brown ink outline #7A5C44, hand-painted crayon and watercolor texture, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.6 圆窗 `win_round`（Window · fixed 木框 + 可亮灯玻璃）

- **资产名**：圆窗 Round Window
- **用途**：圆形窗，嵌于墙面；喜悦心情偏好圆窗（game-concept §5.1 软约束）；落成动画主亮灯对象。
- **几何**：**圆环窗框 + 放射/中心窗棂 + 圆玻璃**；圆环用 8–12 边多边形近似（低多边形）；≤ 120 tri。
- **尺寸**：直径 ≈ **14–16px**，框宽 2px。
- **材质**：同方窗（木框 `#A97A5B` + 半透明玻璃 → 亮灯暖黄 `#F7E8A8` + 描边 `#7A5C44`）。
- **socket**：`window-back`（背，嵌 `wall-front`）。
- **颜色叠加**：木框固定；亮灯暖黄固定。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly round window (circular wooden frame with simple radial muntin), warm wood #A97A5B frame, soft translucent pale-blue glass with a faint #F7E8A8 warm glow hint, gentle wobbly soft-brown ink outline #7A5C44, hand-painted crayon and watercolor texture, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.7 烟囱 `chm_straight_1f`（Chimney · fixed 石材 + tint 帽檐）

- **资产名**：直烟囱 Straight Chimney
- **用途**：立于屋顶，长/超长档更常见；顶可冒一缕轻烟（VFX 挂点）；与屋顶同轴穿出。
- **几何**：**矮胖长方体柱 + 顶部帽檐薄板**（略外挑）+ 可选烟道口内凹；≤ 150 tri。
- **尺寸**：柱高 ≈ **30–36px**（约 1 层），截面 ≈ **12×10px**；帽檐外挑 3–4px。
- **材质**：柱身 `fixed` 烟囱石 `#B8AD9E` + 石缝噪点 + 描边 `#7A5C44`；**帽檐 `tint`**（心情深色或点缀色）。
- **socket**：`chim-bottom`（下，接 `roof-top`）、`chim-top`（上，接空 / 烟 VFX 挂点）。
- **颜色叠加**：石柱固定；帽檐 `modulate = 心情深色`（呼应屋顶，形成「屋顶色 + 深帽」的层次）。
- **AI 提示词**：
  > `Isometric game asset sprite of a low-poly chunky straight chimney (rounded rectangular stone column with a slightly wider cap ledge), stone gray #B8AD9E column with subtle stone texture noise, cap painted in neutral near-white (value-only, tintable accent), gentle wobbly soft-brown ink outline #7A5C44, hand-painted crayon and watercolor texture, low saturation macaron pastel style, cozy miniature diorama, 2:1 isometric view, isolated on transparent background, no ground shadow, no text, no watermark, orthographic, game asset.`

---

### 1.8 草地院 `crd_grass_1x1`（Courtyard · fixed 草地绿）

- **资产名**：草地院 Grass Courtyard
- **用途**：草地庭院地块，长/超长档；提供留白与自然呼吸，作为房屋与街区的「呼吸缝」。
- **几何**：**平面菱形地块**（flat diamond）为主；可选 2–4 簇低矮草丛（小三角面贴花）；≤ 60 tri。
- **尺寸**：1×1 瓦片地块（菱形 128×64px）；可拼 2×2。
- **材质**：`fixed` 草地 `#A9C49A` 平涂 + 深草边缘 `#8FB083` + 随机草丛点 + 噪点；水彩柔晕边缘；出血边 2px。
- **socket**：四边 `ground-edge`（接草地/石板院/小路/地基底）、上 `ground-top`（接 `found-bottom` 或空）。
- **颜色叠加**：固定草地绿；阶段二可做「多房子街区色温微染」，阶段一不变。
- **AI 提示词**：
  > `Isometric game asset tile of a flat grassy courtyard ground tile (2:1 diamond shape), soft green #A9C49A flat wash with slightly darker #8FB083 edge and a few tiny scattered grass tufts, sparse crayon paper grain, gentle watercolor soft edge, low saturation macaron pastel style, cozy miniature diorama, top-down 2:1 isometric orthographic view, tile fills the diamond, transparent background, no ground shadow, no text, no watermark, seamless game tile.`

---

### 1.9 石板院 `crd_stone_1x1`（Courtyard · fixed 石板紫灰）

- **资产名**：石板院 Stone Courtyard
- **用途**：石板铺地庭院，长/超长档；与草地院构成两种庭院材质，增加街区层次。
- **几何**：**平面菱形地块**；石板分块用贴图表达（模型不做分块）；≤ 60 tri。
- **尺寸**：1×1 瓦片地块（菱形 128×64px）。
- **材质**：`fixed` 石板 `#DCD6E0` 平涂 + 石缝深 `#C5BFC9` + 手绘石缝线 + 噪点；出血边 2px。
- **socket**：同草地院（`ground-edge` ×4 / `ground-top`）。
- **颜色叠加**：固定石板紫灰。
- **AI 提示词**：
  > `Isometric game asset tile of a flat stone courtyard ground tile (2:1 diamond shape), soft lavender-gray stone #DCD6E0 flat wash with hand-painted darker grout lines #C5BFC9 between irregular stone blocks, sparse crayon paper grain, gentle watercolor soft edge, low saturation macaron pastel style, cozy miniature diorama, top-down 2:1 isometric orthographic view, tile fills the diamond, transparent background, no ground shadow, no text, no watermark, seamless game tile.`

---

## 2. 扩展件（P1/P2 · 全量 10 类剩余件，规格简表 + 提示词）

> 阶段一先做 §1 的 9 件；以下为 10 类部件库的补齐件，供后续迭代按优先级逐批生成。所有件沿用 §0 的统一规格（等距 2:1、低多边形、手绘贴图、tint/fixed 域）。

### 2.1 地基 `fnd_base_1x1` / `fnd_base_2x2`（P1）

- **用途**：单层/多层底座，所有档位必有；略大于屋身投影，作为「摆件底座」，下接地面。
- **几何**：**圆角扁盒**（或 1–2 级台阶底座），投影略大于墙身 4–6px。
- **材质**：`fixed` 木质/石质底座（`#A97A5B` 或石 `#B8AD9E`）+ 描边。
- **socket**：`found-top`（上，接 `wall-bottom`）、`found-bottom`（下，接 `ground`）。
- **提示词**：`... low-poly rounded plinth base, warm wood/stone, slightly larger than the wall footprint, ...`（补全通用风格 tokens）。

### 2.2 阳台/窗台 `bal_balcony` / `bal_planter`（P2）

- **用途**：外挂阳台 / 花槽窗台，中档起，外挂在 2 层+ 墙的「外挂面」。
- **几何**：外挑小平台 + 圆角栏杆；花槽窗台 = 窗下小槽 + 花。
- **材质**：栏杆 `fixed` 木质；花/花槽 `tint` 点缀色。
- **socket**：背接 `wall-front`（2 层+），下 `empty`，前 `empty`。
- **提示词**：`... small hanging balcony with rounded wooden railing / window planter box with tiny flowers, ...`

### 2.3 附属侧屋 `anx_shed` / `anx_pavilion`（P2）

- **用途**：小库房/小亭，贴主屋一侧，超长档。
- **几何**：矮于主屋的小盒体 + 小坡顶/小亭顶。
- **材质**：墙 `fixed` 米黄、顶 `tint` 心情色（与主屋顶同色系）。
- **socket**：侧贴 `wall-side`，独立地基 `found-bottom`。
- **提示词**：`... small low-poly side shed / pavilion, lower than the main house, tiny sloped roof, ...`

### 2.4 装饰点缀 `dec_*`（P1 少量 / P2 扩充）

- **用途**：花/灯/信箱/小动物/晾衣绳，随机池，全部档位可用，不伤骨架。
- **几何**：极简小件（≤ 60 tri/件），圆润黏土感。
- **材质**：主体 `tint` 心情点缀色或 `fixed` 自然色，按件定。
- **socket**：附挂件，无独立 socket（挂于 `wall-front`/庭院/屋顶）。
- **提示词**：`... tiny decorative prop (flower / lamp / mailbox / small animal), chunky clay-like low-poly, ...`

> 装饰件具体清单与心情-装饰主题映射（愤怒→无装饰、孤独→留白多，见 game-concept §5.1）在阶段二按需细化，此处只给类别级规格。

---

## 3. socket 邻接兼容矩阵（汇总速查）

> 行 = 左侧 socket，列 = 可匹配的右侧 socket。✅ = 合法连接。

| ↓ 左 \ 右 → | `ground` | `found-top` | `found-bottom` | `wall-top` | `wall-bottom` | `wall-front` | `wall-side` | `roof-bottom` | `roof-top` | `door-back` | `door-front` | `window-back` | `chim-bottom` | `chim-top` | `ground-edge` | `ground-top` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `wall-bottom` | — | ✅ | — | ✅ | — | — | — | — | — | — | — | — | — | — | — | — |
| `wall-top` | — | — | — | — | ✅ | — | — | ✅ | — | — | — | — | — | — | — | — |
| `wall-front` | — | — | — | — | — | — | — | — | — | ✅ | — | ✅ | — | — | — | — |
| `wall-side` | — | — | — | — | — | — | ✅ | — | — | — | — | — | — | — | — | — |
| `roof-bottom` | — | — | — | ✅ | — | — | — | — | — | — | — | — | — | — | — | — |
| `roof-top` | — | — | — | — | — | — | — | — | — | — | — | — | ✅ | — | — | — |
| `found-bottom` | ✅ | — | — | — | — | — | — | — | — | — | — | — | — | — | — | ✅ |
| `ground-edge` | — | — | ✅ | — | — | — | — | — | — | — | — | — | — | — | ✅ | — |
| `chim-top` | — | — | — | — | — | — | — | — | — | — | — | — | — | ✅/empty | — | — |

> 说明：`door-front` / `chim-top` / 各朝外顶端最终都落到 `empty`（天空/空地），表内以 `—` 表示无需约束或由 `empty` 兜底；`empty` 与任意 socket 均可安全闭合，避免死局。

---

## 4. 与 Godot 4.7.2 原型对接

### 4.1 建议目录结构（工程根 `D:/memory-harbor/src/`）

```
src/                              # Godot 工程根
├── project.godot
├── assets/
│   ├── textures/
│   │   ├── wfc/                  # WFC 部件贴图（本文件产出）
│   │   │   ├── roof/             # rof_*.png
│   │   │   ├── wall/             # wal_*.png
│   │   │   ├── door/             # dor_*.png
│   │   │   ├── window/           # win_*.png
│   │   │   ├── chimney/          # chm_*.png
│   │   │   ├── courtyard/        # crd_*.png
│   │   │   ├── foundation/       # fnd_*.png
│   │   │   ├── balcony/          # bal_*.png
│   │   │   ├── annex/            # anx_*.png
│   │   │   └── deco/             # dec_*.png
│   │   ├── ground/               # 场景底色（草地/水面/沙滩/天空/纸底）
│   │   └── vfx/                  # 萤火虫/花瓣/光尘粒子贴图
│   ├── meshes/                   # 几何体（.glb / .obj），或由 GDScript 程序化生成
│   ├── materials/                # .tres 材质（含 tint 参数的 StandardMaterial3D）
│   └── shaders/                  # tint ramp shader（可选，精确三调用）
└── scripts/                      # WFC / 装配 / 生成逻辑（工程师）
```

### 4.2 命名约定（避中文路径，全英文小写 snake_case）

- 贴图：`{cat}_{subtype}_{footprint|height}.png`（见 §0.5）。
- 模型：与贴图同名 `.glb`（如 `rof_gable_1x1.glb`）。
- 材质：`{cat}_{subtype}.tres`；tint 材质后缀 `_tint`（如 `rof_gable_tint.tres`）。
- 心情色常量：集中在一个 `mood_palette.gd` / `.tres` 资源，7 档 × 三调 HEX 直接引用（渲染权威，见 art-bible §2.3），避免散落魔法数。

### 4.3 贴图导入建议（Godot）

| 项 | 建议 |
|---|---|
| 格式 | PNG（RGBA，带 alpha，透明背景） |
| 尺寸 | 地面件 256×128；竖向件 128×128 / 256×256（2 的幂） |
| 过滤 | `Linear`（手绘水彩柔和）+ `Mipmaps: On` |
| 压缩 | 移动端 `VRAM Compressed`（Basis/ETC2，透明用 ASTC 按平台）；原型期可先 `Uncompressed` 保证色彩准确 |
| 出血 | 2px bleed 已内置，导入时**不要**开 `Fix Alpha Border`（会破坏手绘柔边） |
| tint 件 | tint 贴图建议同时导出一份纯灰阶（去色相）以利 modulate 后不发脏 |

### 4.4 装配/材质对接要点

1. **分 mesh 分材质**：每件按「tint 域」拆分 mesh——如屋顶 = 1 个 tint mesh（灰阶贴图 + `modulate`），墙 = 1 个 fixed mesh（彩色贴图）。门 = fixed 门板 mesh + tint 把手 mesh。这样 modulate 只作用于该染色的 mesh，不发脏固定色。
2. **tint 材质**：`StandardMaterial3D`，`albedo_texture` = 灰阶贴图，`albedo_color = 心情主色`（modulate 即乘上该色）；`roughness` 偏高（≈0.9）避免高光，`metallic = 0`。
3. **亮灯窗**：玻璃用独立 emissive 材质，落成动画把 `emission` 从 0 渐变到暖黄 `#F7E8A8`（或切换 `albedo`），并叠加一次柔和 Bloom（art-bible §6）。
4. **阴影**：引擎统一「柔和方向光 + 大比例环境光」，贴图不带落地阴影（art-bible §6.1）。
5. **确定性**：所有 tint 主色来自 `seed = hash(text)` 派生 → 落到 7 档三调色板（渲染权威），**不随机取自由色**（game-concept §5.0）。
6. **WFC socket 落地**：工程师把 §0.3 的 socket 名作为 `StringName` 常量存到瓦片资源的 `sockets: Array[StringName]`，装配时按 §3 矩阵做同名配对；本文件 §1 每件已给出其 socket 清单。

### 4.5 性能预算

- 单栋房子 ≤ 800 tri；贴图按上述 PoT 尺寸；`draw call` 通过「每 mesh 一个材质 + 可选图集合并」控制，原型期单件独立贴图即可，量产后合并为 1–2 张图集（Atlas）再优化。

---

*本规格为阶段一美术资产落地基线；后续每件资产生成后回填 `asset-manifest.md` 的「状态」列，并对偏离美术圣经处做标注。*
