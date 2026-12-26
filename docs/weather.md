# 天气（晴天 / 雨天 / 雪天 · 跟随当地）

一句话：右上角那颗「天气 · …」能选 **跟随当地 / 晴天 / 雨天 / 雪天 / 关掉天气**；
三个端（安卓 APK、Windows exe、网页版）跑的是同一份代码，所以表现一致。

## 1. 用户看到什么

| 档位 | 画面 |
|------|------|
| 跟随当地 | 按出口 IP 定位到的城市，取当地现在的天气码，落到下面三档之一。面板底下的 小字会写「跟随当地 · 北京 · 晴」 |
| 晴天 | 什么都不加，和以前完全一样 |
| 雨天 | 全屏雨丝 + 主光压到 55%、色温偏冷灰；屋顶瓦面反光更灰 |
| 雪天 | 全屏雪花 + 屋顶积雪 + 檐口挂雪 + 楼梯踏步积雪 + 地面铺白；天光提亮、整体偏蓝白 |
| 关掉天气 | 不下雨不下雪也不调光；**连"跟随当地"取到的雨也不许自己冒出来** |

- 位置：顶栏身份牌下面那颗小胶囊，点开是五档小面板。
- 存档：`weather.json` 落在当前港湾的数据目录里（跟人走、不跟设备走），
  共建港湾里所有人共用一份 —— 天气是"这座城的天"。
- 离线：取不到就停在上一次取到的那个天；**从没取到过就是晴**。不弹提示、不挡操作。

## 2. 为什么这么分

- **三档而不是十几档**：这一版只有"晴 / 雨 / 雪"三种能一眼看出差别的天。
  云、雾、毛毛雨都归到晴 —— 否则一半时间停在"灰"，玩家分不清"我选了晴"和"今天阴"。
- **跟随当地 ≠ 精确定位**：按出口 IP 到城市级就够天气库用了，而且安卓不弹权限、
  浏览器不弹授权框。少一次授权，就少一次"点错了就再也开不了"的客服。
- **调光而不是只加粒子**：雨里太阳还是正午的白，读起来像"晴天里有人在楼上泼水"。
  调光只改 `DayNight` 出来的那份色板（主光 / 天光 / 背景 / 后处理染色），
  昼夜逻辑一个字没动。

## 3. 代码在哪

| 文件 | 干什么 |
|------|--------|
| `scripts/world/weather.gd` | 状态（mode / resolved）、存档、联网两步取当地天气、粒子、调光、积雪开关 |
| `scripts/ui/main.gd` | 胶囊与五档面板（`_build_weather` / `_toggle_weather_menu`）、`_apply_daylight` 里过一遍 `WEATHER.adjust_palette`、每帧让粒子云跟着 `_cam_target` |
| `scripts/rendering/town_mesher.gd` | 屋顶雪片（`SNOW_roof`）、檐口挂雪（`SNOW_eave`）、平顶积雪（`SNOW_flat`）、楼梯积雪（`SNOW_stairs`） |
| `scripts/rendering/scenery.gd` | 地面雪（`SNOW_ground`，按格拼、跳过湖面） |
| `docs/android-install.md` | 安装 / 真机验收清单 |

积雪不重建场景：房子建的时候顺手把一张白片埋进去（名字以 `SNOW_` 开头、默认藏着），
切天气只是 `visible = true/false` —— `Weather.apply_snow()` 递归找一遍。
写心事重建城镇之后，`_rebuild()` 会按当前天气重新露一次。

## 4. 联网（不需要 key）

```
GET https://ipwho.is/                     → latitude / longitude / city
GET https://api.open-meteo.com/v1/forecast?latitude=..&longitude=..&current=weather_code
```

两个都开 CORS，浏览器里也能直连。半小时取一次（`REFRESH_SECS`）。
任何一步失败都不报错，只是安静地退回上一档。安卓需要 `INTERNET` 权限（普通权限，
装的时候就给了，不弹窗）。

WMO 天气码 → 三档：

| 码 | 档 |
|----|----|
| 71 / 73 / 75 / 77 / 85 / 86 | 雪 |
| 51–67 / 80–82 / 95–99 | 雨 |
| 其余（0–3、45、48…） | 晴 |

## 5. 自检

```bash
# 码表 / 五档切换 / 粒子互斥 / 积雪开关 / 调光 / 胶囊文案
Godot --headless --path src -- --demo --weathertest      # → WEATHERTEST ok=true

# 出图：把天气钉死在某一档（不改存档）
Godot --path src -- --demo --day --weather=snow --wxview --shot   # 235/236 两张
Godot --path src --resolution 540x1200 -- --touchui --demo --weathermenu --shot
```

`--weather=auto|clear|rain|snow|off` 只影响这一次运行（`WEATHER.no_save = true`）。
