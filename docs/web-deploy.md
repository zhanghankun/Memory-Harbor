# 网页版（浏览器直接玩）

给三类人兜底：**iPhone（iOS 装不了 APK）、纯血鸿蒙（鸿蒙 5/6 不支持 APK）、以及试了几次都没装上安卓包的测试者**。

## 一、怎么玩

地址：**https://memory-harbor.app.workbuddy.host/?sharecode=QQ54GYUQOV**
（地址固定，以后更新版本只换内容不换地址）

> **`?sharecode=QQ54GYUQOV` 不能丢**：只打开域名会看到「链接不完整 / 链接缺少必要信息」的提示页（403），
> 不是游戏坏了。发给好友时整条链接（含 sharecode）一起发；资源文件也靠首次打开时种的 `__wb_rsc` cookie 才放行。

1. 手机或电脑的浏览器打开即可（Safari / Chrome / 鸿蒙浏览器都行；微信里若白屏，点右上角「在浏览器中打开」）
2. 等加载条走完（首次要下 35 MB 左右 —— 服务端 gzip 之后，见下第五节）
3. 建议「添加到主屏幕」，以后点图标直接全屏，跟 App 差不多

- iOS 需要 **iOS 15 以上**（Godot 4 的 web 版要 WebGL2）
- 安卓手机浏览器也可以，但既然能装 APK，优先用 APK（有通知）

## 二、和另外两端的差别

| | 网页版 | 安卓版 | 电脑版 |
|---|---|---|---|
| 需要安装 | 不用 | 要 | 要 |
| 每天提醒通知 | **没有** | 有 | **没有**（网页关掉就不在了） |
| 首屏速度 | 首次 15 MB / 之后走缓存 | 装完即开 | 装完即开 |
| 存档位置 | 浏览器本地（IndexedDB） | 手机应用目录 | `%APPDATA%\Godot\app_userdata\Memory Harbor` |
| 3D 性能 | 中（手机浏览器发热明显） | 好 | 最好 |

**网页版没有通知**是硬限制：浏览器里的网页在关掉标签页后不能自己弹提醒，要做到那一步得注册 Service Worker + 推送服务端，属于「服务器那摊事」，按之前的约定留到最后。

## 三、存档：能留，但只在同一个浏览器里

- 存在浏览器的 IndexedDB（库名 `userfs`），**换浏览器、换手机、清浏览器数据都会丢**
- 换版本不丢（只要网址不变 —— 网址就是存档的"钥匙"）
- 想跨设备搬，还是得等「导出存档」功能

同一个人的数据在网页版和 App 版之间**不互通**（一个在浏览器里，一个在应用目录里）。

## 四、手机上的操作

和安卓版一致：

- **单指拖动** = 平移
- **双指拖动** = 转视角
- **双指捏合** = 缩放
- **点一下** = 选中格子
- 放置/搬家模式：**长按 450ms** 取消，或点右下角「✕ 取消」

电脑上打开网页版则完全是桌面操作（滚轮缩放、左键拖动平移、右键拖动转视角）。

## 五、首屏体积（首次打开）

| 文件 | 原始 | gzip 后 |
|---|---|---|
| index.side.wasm（引擎） | 42.0 MB | 10.1 MB |
| index.pck（游戏本体） | 22.3 MB | 21.9 MB |
| index.js + 其余 | 2.9 MB | 0.4 MB |
| **合计** | 68.0 MB | **34.4 MB** |

- **一定要带 gzip 发布**：托管若直接 `python -m http.server`（不压缩），首屏就是 68 MB，手机上要等很久。
  用目录里的 `serve.py`（`language: python`、`startCmd: "python serve.py"`，它读 `PORT`、按 `Accept-Encoding` 现场 gzip）能降到 34 MB。
- pck 里约 17 MB 是字体：霞鹜文楷 Lite 11.6 MB（手写体）+ 思源黑体 4.2 MB（Web 中文字体）+ Noto Emoji 0.9 MB（礼物盒里的 emoji，
  OFL）。字体都驻留在 pck 里，gzip 收益不大；之所以不用系统字体：浏览器里拿不到系统字体，`SystemFont` 在 web 上解析为空。
- 手机浏览器 DPR 3~4：导出后 `tools/build_all.sh` 会往 `index.html` 注入 `wb-dpr-cap` 脚本，把 `devicePixelRatio` 封顶 1.5，
  画布像素少一半以上（发热/掉帧明显缓解，桌面 DPR 1 不受影响）。

## 六、自己重新发布

```bash
bash tools/build_all.sh        # 三端一起出（网页版在 dist/web/）
```

只出网页版：

```bash
"/d/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe" \
  --headless --path D:/memory-harbor/src \
  --export-release "Web" "D:/memory-harbor/dist/web/index.html"
```

本地预览（**必须走 http，不能双击 index.html**，`file://` 下 wasm 加载会被浏览器拦）：

```bash
cd dist/web && python -m http.server 8188
# 浏览器打开 http://127.0.0.1:8188/index.html
```

## 七、技术选型备忘

- 用**单线程**模板（`variant/thread_support=false`）：多线程版要求服务器返回 COOP/COEP 跨源隔离头，静态托管一般不给，一给不到就是白屏。单线程到处都能跑
- Godot 4.7.2 的模板包里没有 `web_nothreads_*.zip`，只有 `web_dlink_nothreads_*.zip`；导出器找的是前者，所以把 dlink 版**拷成标准名**放在 `export_templates/4.7.2.stable/` 下（已就位）
- 渲染走 `gl_compatibility`（WebGL2），浏览器里只有这条路可靠
- 字体子集没有做：用户会随手写生僻字，全量 30890 字只占 4 MB，不值得为省 3 MB 冒缺字的风险

## 八、已知限制

1. 无通知（见上）
2. 首次加载 15 MB，弱网要等；之后走浏览器缓存
3. 手机浏览器发热 / 掉帧比原生 App 明显，尤其村子建大以后
4. iOS Safari 的地址栏会占掉一点高度，安全区已做避让但需真机再核一次
5. 微信内置浏览器有时会拦截 WebGL 或限制内存，遇到白屏请让测试者点右上角「在浏览器中打开」
