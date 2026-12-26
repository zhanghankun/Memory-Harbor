# 用户数据保留规则（长期约束）

> 一句话：**玩家的笔记、城镇、港湾货币、装饰，全都存在"应用数据目录"里，不在安装包里。**
> 只要下面三条不破，换多少个新版本，用户数据都会自动沿用，不需要任何操作。

---

## 一、数据到底存在哪

安装包（`.apk` / `.exe`）里**没有**用户数据。用户数据是运行时写在系统给应用的私有目录里的：

| 端 | 路径 |
|---|---|
| 电脑（Windows） | `C:\Users\<用户名>\AppData\Roaming\Godot\app_userdata\Memory Harbor\` |
| 手机（Android） | 应用私有目录 `/data/data/com.pengchengai.memoryharbor/files/`（普通用户看不到，也不需要看到） |
| 网页版 | 浏览器的 IndexedDB（库名 `userfs`，键前缀 `/userfs/godot/app_userdata/Memory Harbor/`） |

目录里有什么：

| 文件 | 内容 |
|---|---|
| `accounts/` | 账号列表、上次登录的是谁 |
| `shared/` | 共建港湾（多人共用一座城） |
| `memory_harbor_notes.json` | 记事本：所有心事、页码、心情 |
| `memory_harbor_profile.json` | 个人设置：港湾货币、生活水平、已解锁的东西 |
| `note_images/` | 心事里配的图（按文件名引用，所以存档本身很小） |
| `notifier.json` | 上次提醒时间 |

**网页版的存档只在"那个浏览器"里**：存在浏览器本地（IndexedDB），换浏览器、换手机、清「站点数据」都会丢；而且和 App 版**不互通**。网页版是给装不了 App 的人兜底用的，不要当作正式存档位置。详见 `docs/web-deploy.md`。

---

## 二、三条铁律（改了就丢数据）

这三样决定了"新版本去哪里找旧数据"。**任何一条变了，程序就会去一个空目录，表现成"存档没了"（其实还在旧目录里）。**

### 1. 项目名不能改 —— `project.godot` 的 `config/name`

```ini
[application]
config/name="Memory Harbor"
```

电脑端的存档目录名就是它（`app_userdata\Memory Harbor\`）。
改了 → 指向新目录 → 数据看起来丢了。

### 2. Android 包名不能改 —— `export_presets.cfg` 的 `package/unique_name`

```
package/unique_name="com.pengchengai.memoryharbor"
```

手机的私有目录是按包名分的。改了包名 = 系统认为这是另一个应用 = 数据从零开始。

### 3. Android 签名不能换 —— 现在用的是 debug keystore

```
C:\Users\<用户名>\AppData\Roaming\Godot\keystores\debug.keystore
```

**签名和已装应用不一致的包，Android 拒绝覆盖安装**，必须先卸载旧的 → 卸载会连数据一起删。

> 以后如果要出正式包（release + 自己的 keystore），会踩到这条：
> 从 debug 切到正式签名，用户必须先卸载。所以**要么一开始就用正式签名，
> 要么在切换时明确告知测试者"这一次会清空，请先记下内容"**。
> 现在测试阶段用 debug 最省事，先别换。

---

## 三、换新版本的标准流程

### 手机端

```
adb install -r "D:\memory-harbor\dist\记忆港湾-手机版.apk"
```

关键是 `-r`（覆盖安装，保留数据）。或者在手机上直接点开新 APK 安装，系统也会当"升级"，数据保留。

**绝对不要**先卸载再装 —— 卸载就清数据了。

### 电脑端

直接把新的 `记忆港湾-电脑版.exe` 覆盖旧的即可。exe 本身不带数据，放哪、叫什么名都不影响。

---

## 四、测试者跨设备 / 换手机怎么办

现在**没有内置的"导出存档"按钮**，只能手动拷目录。

### 电脑 → 电脑 / 备份

复制整个 `app_userdata\Memory Harbor\` 文件夹即可。存档本身很小（不含配图时几十 KB，含图也就几 MB）。

### 手机 → 手机

需要 root 或 `adb backup`，比较麻烦。**如果测试者有换机需求，我可以加一个「导出存档 / 导入存档」按钮**（导出一个 `.zip`，通过微信发给自己），工作量不大，说一声就做。

### 手机 ↔ 电脑

两端存档格式一致（都是同一套 JSON），理论上可以互相拷。但路径不同，也需要那个导出功能才方便。

---

## 五、出包前自检（防止手滑改坏）

每次要发新版前，跑这条确认三样没变：

```
cd /d/memory-harbor/src
grep "config/name" project.godot
grep "package/unique_name" export_presets.cfg
```

应该是：
```
config/name="Memory Harbor"
package/unique_name="com.pengchengai.memoryharbor"
```

两条都对，就放心发。

---

## 六、出包命令

```
bash tools/build_all.sh
```

一次出两端：`dist/记忆港湾-手机版.apk`（debug 签名，直接装）+ `dist/记忆港湾-电脑版.exe`（release，给苹果用户/没安卓机的人）。

两个文件名固定、覆盖旧的，但**不影响用户数据**（数据不在这里面）。

---

## 七、如果哪天不得不改（应急迁移）

假设真的必须改项目名或包名，别直接改，按这个顺序：

1. 先在新版本里加一段"启动时检查旧目录，有数据就搬过来"的迁移代码
2. 发一版过渡版本，让用户先升级到这版（数据被搬走）
3. 再发改了名字的正式版

Android 改包名没法自动迁移（两个包完全隔离），只能靠"导出存档 → 卸载 → 装新版 → 导入存档"，所以那个导出功能到时候是必需的。
