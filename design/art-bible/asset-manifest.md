# 《Memory Harbor》主资产清单（Asset Manifest）

> 版本：v0.1 · 阶段一
> 作者：林绘澄（美术总监）
> 关联：`design/art-bible/art-bible.md`（视觉身份）、`design/art-bible/asset-specs.md`（逐资产规格 + AI 提示词）
> 引擎：Godot 4.7.2 · 等距 2:1 · 低多边形 + 手绘贴图

## 0. 状态标记约定

| 状态 | 含义 |
|---|---|
| `待生成` | 尚未用 AI/手绘产出贴图 |
| `已生成` | 贴图已产出（含 AI 生成待人工校验） |
| `已导入` | 已放入 `src/assets/` 并通过 Godot 导入 |
| `已验收` | 通过视觉审计（命名/尺寸/风格/与美术圣经对齐） |

优先级：`P0`（阶段一最小集，必做）/ `P1`（重要扩展）/ `P2`（后续迭代）。

---

## 1. WFC 部件库（阶段一最小集 9 件 + 扩展件）

### 1.1 阶段一 P0 最小集（9 件）

| ID | 资产名 | 文件名（全英文） | 类别 | 优先级 | 状态 | 贴图尺寸（px） | 格式 | 颜色域 | 面数预算 | AI 提示词 |
|---|---|---|---|---|---|---|---|---|---|---|
| P0-01 | 山墙屋顶 Gable Roof | `rof_gable_1x1.png` | roof | P0 | 待生成 | 256×256 | PNG(alpha) | tint | ≤200 tri | 已写（asset-specs §1.1） |
| P0-02 | 直墙 Straight Wall | `wal_straight_1f.png` | wall | P0 | 待生成 | 128×128 | PNG(alpha) | fixed | ≤150 tri | 已写（§1.2） |
| P0-03 | 转角墙 Corner Wall | `wal_corner_1f.png` | wall | P0 | 待生成 | 128×128 | PNG(alpha) | fixed | ≤250 tri | 已写（§1.3） |
| P0-04 | 拱门 Arch Door | `dor_arch_1f.png` | door | P0 | 待生成 | 128×128 | PNG(alpha) | fixed+tint | ≤120 tri | 已写（§1.4） |
| P0-05 | 方窗 Square Window | `win_square.png` | window | P0 | 待生成 | 128×128 | PNG(alpha) | fixed+emissive | ≤100 tri | 已写（§1.5） |
| P0-06 | 圆窗 Round Window | `win_round.png` | window | P0 | 待生成 | 128×128 | PNG(alpha) | fixed+emissive | ≤120 tri | 已写（§1.6） |
| P0-07 | 直烟囱 Straight Chimney | `chm_straight_1f.png` | chimney | P0 | 待生成 | 128×128 | PNG(alpha) | fixed+tint | ≤150 tri | 已写（§1.7） |
| P0-08 | 草地院 Grass Courtyard | `crd_grass_1x1.png` | courtyard | P0 | 待生成 | 256×128 | PNG(alpha) | fixed | ≤60 tri | 已写（§1.8） |
| P0-09 | 石板院 Stone Courtyard | `crd_stone_1x1.png` | courtyard | P0 | 待生成 | 256×128 | PNG(alpha) | fixed | ≤60 tri | 已写（§1.9） |

### 1.2 扩展件（10 类全量剩余 · P1/P2）

| ID | 资产名 | 文件名（全英文） | 类别 | 优先级 | 状态 | 贴图尺寸（px） | 格式 | 颜色域 | 面数预算 | AI 提示词 |
|---|---|---|---|---|---|---|---|---|---|---|
| P1-01 | 地基底座 Foundation Base | `fnd_base_1x1.png` | foundation | P1 | 待生成 | 256×128 | PNG(alpha) | fixed | ≤100 tri | 简写（§2.1） |
| P1-02 | 地基底座(2×2) | `fnd_base_2x2.png` | foundation | P1 | 待生成 | 256×256 | PNG(alpha) | fixed | ≤200 tri | 简写（§2.1） |
| P1-03 | 花/灯/信箱等装饰 | `dec_*.png`（多件） | deco | P1 | 待生成 | 128×128 | PNG(alpha) | fixed/tint | ≤60 tri/件 | 简写（§2.4） |
| P2-01 | 外挂阳台 Balcony | `bal_balcony.png` | balcony | P2 | 待生成 | 128×128 | PNG(alpha) | fixed+tint | ≤150 tri | 简写（§2.2） |
| P2-02 | 花槽窗台 Planter | `bal_planter.png` | balcony | P2 | 待生成 | 128×128 | PNG(alpha) | fixed+tint | ≤120 tri | 简写（§2.2） |
| P2-03 | 小库房 Annex Shed | `anx_shed.png` | annex | P2 | 待生成 | 256×256 | PNG(alpha) | fixed+tint | ≤250 tri | 简写（§2.3） |
| P2-04 | 小亭 Pavilion | `anx_pavilion.png` | annex | P2 | 待生成 | 256×256 | PNG(alpha) | fixed+tint | ≤250 tri | 简写（§2.3） |
| P2-05 | 小动物等装饰 | `dec_*.png`（多件） | deco | P2 | 待生成 | 128×128 | PNG(alpha) | fixed/tint | ≤60 tri/件 | 简写（§2.4） |

---

## 2. 场景底色（Scene Base）

> 供街区网格 WFC 与沙盘留白使用（art-bible §2.1）。多为大面积平铺/平涂，阶段一先做草地与纸底，其余按需。

| ID | 资产名 | 文件名 | 优先级 | 状态 | 贴图尺寸 | 格式 | 颜色 HEX | 说明 |
|---|---|---|---|---|---|---|---|---|
| S-01 | 草地 Grass | `ground_grass.png` | P0 | 待生成 | 256×128 | PNG(alpha) | `#A9C49A` / 深 `#8FB083` | 街区主地块 |
| S-02 | 纸底 Paper | `ground_paper.png` | P0 | 待生成 | 256×256 | PNG(alpha) | `#F6F1E7` | UI/留白纸底 |
| S-03 | 水面 Water | `ground_water.png` | P1 | 待生成 | 256×128 | PNG(alpha) | `#A7CBDE` / 深 `#8FB8CE` | 池塘/岸边 |
| S-04 | 沙滩 Sand | `ground_sand.png` | P1 | 待生成 | 256×128 | PNG(alpha) | `#E9DCBD` | 留白地 |
| S-05 | 天空 Sky | `ground_sky.png` | P1 | 待生成 | 256×256 | PNG(alpha) | `#E8F0EC` | 背景 |
| S-06 | 地砖 Stone | `ground_stone.png` | P1 | 待生成 | 256×128 | PNG(alpha) | `#DCD6E0` | 广场/小路 |

---

## 3. 心情色板（Mood Palette · 渲染权威）

> 已是定稿色值，**无需生成贴图**，由程序以常量资源落地（art-bible §2.3）。列出仅供资产清单闭环引用。

| ID | 心情 | 主色 | 浅色 | 深色 | 图标 | 屋顶形状线索 |
|---|---|---|---|---|---|---|
| M-01 | 平静 Calm | `#A8CFC2` | `#C8E2D9` | `#7FAE9F` | 🍃 | 缓坡平顶 |
| M-02 | 喜悦 Joy | `#F7C96B` | `#FBE3A8` | `#D9A63D` | ☀ | 高耸上扬尖顶 |
| M-03 | 期待 Anticipation | `#93C7EC` | `#C2E2F6` | `#5F9BC6` | 🌱 | 尖顶+风向标 |
| M-04 | 忧伤 Sadness | `#8B9BC0` | `#B6C2D8` | `#5E6C8E` | ☁ | 低垂缓坡顶 |
| M-05 | 愤怒 Anger | `#D98B78` | `#E8B3A6` | `#A85F4C` | 🔥 | 陡峭尖锐顶 |
| M-06 | 孤独 Loneliness | `#AEB3BA` | `#CDD1D6` | `#858A91` | 🌙 | 单坡简洁平顶 |
| M-07 | 思念 Longing | `#C0A3D0` | `#D8C2E2` | `#967BA8` | 💌 | 圆润弧形顶 |
| M-00 | 中性/默认 | `#E3D5B8` | `#F0E7D2` | `#C4B390` | — | 平顶 |

---

## 4. 建筑材质常量（Building Materials）

> 固定中性色，供贴图直接烧色（art-bible §2.2），无需 tint。

| 名称 | HEX | 用途 |
|---|---|---|
| Roof Red | `#C9745A` | 屋顶中性占位（正式被心情 tint 覆盖） |
| Roof Orange | `#D9925B` | 屋顶高光/次屋顶 |
| Wall Cream | `#F1E6CF` | 墙面米黄 |
| Wall White | `#F7F0E2` | 墙面白亮部 |
| Wood | `#A97A5B` | 门窗框/横梁 |
| Wood Dark | `#8A6248` | 木阴影 |
| Chimney Stone | `#B8AD9E` | 烟囱石 |
| Trim Dark | `#7A5C44` | 描边/结构线 |

---

## 5. UI 与 VFX（P0 场景相关，P1 扩展）

| ID | 资产名 | 文件名 | 优先级 | 状态 | 说明 |
|---|---|---|---|---|---|
| UI-01 | 输入卡片 | `ui_input_card.png` | P0 | 待生成 | 白底 `#F7F0E2` + 软投影 + 圆角 |
| UI-02 | 主按钮 | `ui_button_primary.png` | P0 | 待生成 | 胶囊形，底色=心情色 |
| UI-03 | 心情指示图标 ×7 | `ui_mood_icon_*.png` | P0 | 待生成 | 🍃☀🌱☁🔥🌙💌 双通道（色+图标） |
| VFX-01 | 萤火虫 | `vfx_firefly.png` | P1 | 待生成 | 暖黄 `#F7E8A8` 柔光点 |
| VFX-02 | 花瓣 | `vfx_petal.png` | P1 | 待生成 | 粉/白 `#F2D7E2` |
| VFX-03 | 光尘 | `vfx_dust.png` | P1 | 待生成 | 米白 `#FFF7E0` |
| CH-01 | 居民黏土小人 | `dec_resident.png` | P1 | 待生成 | 圆形头+圆润身，1–2 tile 高 |

---

## 6. 清单状态小结

- **阶段一 P0 最小集：9 件 WFC 部件 + 2 件场景底色 + UI 3 项 = 全部 `待生成`**，AI 提示词已在 `asset-specs.md` 就绪，可直接投喂 Stable Diffusion / Midjourney。
- **渲染权威色板（7 档三调）已定稿**，无需生成，直接以 `mood_palette` 常量资源落地。
- 下一步：美术按 `asset-specs.md` §1 提示词产出 9 件贴图 → 人工校验风格一致性 → 回填本清单「状态」为「已生成」→ 交工程师导入 `src/assets/textures/wfc/`。

---

*命名规范、格式、尺寸预算已与项目技术偏好（Godot 4.7.2 / 移动端 / 等距 2:1）对齐；任何偏离美术圣经处需在此标注。*
