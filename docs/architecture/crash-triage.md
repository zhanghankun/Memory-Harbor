# 安卓"无征兆闪退"排查手册（第二轮 · 已有一份真机心跳数据）

> 用户原话（12-19 第一轮）：「手机端的闪退是没有征兆的闪退，没有操作也会闪退。」
> 第二轮补充：「开飞行模式仍然闪退」「不操作也会闪退」「进港湾大约半分钟闪退两次」。
> 本文是**排查手册 + 假设清单 + 本轮落地埋点**，不是结论文档。
> 真机：**红米 K90（Xiaomi 2510DRK44C）· Android 17 / SDK 37 · HyperOS · APK 1.0.0 debug 包**。

---

## 0. 第二轮现场数据：真机 heartbeat 时间线

诊断 zip 里**没有 crash.log**（Java 的 `UncaughtExceptionHandler` 一次都没抓到）。
只有 `heartbeat.log`（上一版是 20 秒一行）：

```
19:39:56.597 session start → 19:39:56.652 resumed
19:40:06.600 session start（新进程，heap=11.9/256MB，说明上一进程 <10s 内死掉，没有 session end）
19:40:26 resumed=1 heap=3.2/256MB avail=2702MB lowmem=0 imp=100
19:40:46 resumed=1 heap=3.5
19:40:56.926 paused（后一进程 19:41:05 才 session start → 说明在后台/暂停后死亡，无 session end）
19:41:05 session start → resumed；19:41:25 heap=3.1；19:41:45 heap=4.1
19:41:57.896 新 session start（上一进程约 52s 时死，无 session end）
19:41:57 session start → 19:42:17 resumed=1 heap=2.9；19:42:30 导出日志（此进程存活）
```

读法（每个进程从头到尾）：**有 `session start`，没有 `session end (normal)`；中间没有 `onDestroy`；
Java 堆只有 3~12MB，系统可用内存 2.6~3.3GB，`lowmem=0`，`imp=100`（前台）。**
4 个进程里 3 个在 10~52 秒内**突然消失**，其中一个死在 `paused` 之后（切出去/熄屏后被干掉或自己崩了）。

---

## 1. 由这份时间线能得出的结论

### 1.1 已经排除的（可以不再花时间）

| 假设 | 为什么被证伪 |
|---|---|
| Java 层未捕获异常（NPE 之类） | `crash.log` 是**空的** —— `CrashLogger` 上一轮就装了，真有 Java 异常它一定会写。 |
| 被 LMK / 内存不足杀掉 | `avail` 2.6~3.3GB、`lowmem=0`、`imp=100`（前台进程，Android 最不容易挑它下手）；Java 堆 3~12MB 更是毫无压力。**内存完全不像。** |
| 正常退出（用户划掉 / 系统正常回收） | 正常退出会走 `onDestroy` → 写 `session end (normal)`。**三个进程都没有。** |
| 桌面端 / 网页端问题 | 问题只在 APK。 |
| 登录 / 存档写坏 | `--selftest` 全绿（`roundtrip ok=0 bad=0`）。 |
| 16KB 页对齐 | 上一轮已核对，结论是已 OK。（仓库里没有单独记录，需要复核时查构建产物 ELF 段。） |

### 1.2 剩下的可能（按嫌疑从高到低）

| # | 假设 | 与这份数据的吻合点 | 下一个证伪/证实手段 |
|---|---|---|---|
| **1** | **原生层崩溃**（`SIGSEGV` / `SIGABRT` / `SIGILL`）：C++ 引擎、GL 驱动、shader 编译、第三方 .so | 无 crash.log、无 session end、秒级~几十秒就死、与"有没有人操作"无关、与"有没有网"无关 | **新抓的 `logcat.txt`** 里找 `Fatal signal` / `SIGSEGV` / `DEBUG` / `libc`；其次看 **`trace.log` 最后一行**（Godot 侧最后打出来的东西）。有 USB 时 `adb logcat -d -b crash` / `adb bugreport` 的 tombstones。 |
| **2** | **Java → GDScript 桥接抛异常穿过 JNI**：`HarborNotify` 的静态方法被 `JavaClassWrapper` 反射调用，Java 异常回到原生线程 = 进程 abort，**且 crash.log 收不到** | 同样是"无 crash.log 的突然死"；而且这些方法在**无操作时也会被调**（`_harbor_updates_check` 起的 15 分钟后台轮询、App 启动时的通知排程 / 权限查询） | 本轮已把 **所有** GDScript 可调用的 `public static` 方法包 `try/catch(Throwable)`（见 §3.3）。如果加固后再不崩 → 就是它。 |
| **3** | **引擎自己要求退出**（`onGodotForceQuit`：GL 上下文丢失 / 主循环异常） | 同样无 crash.log、无 session end | 本轮已在 `onGodotForceQuit` 里写一行心跳 `onGodotForceQuit: 引擎要求退出`。**看到这行** → 走这条；**没有这行** → 不是它（是被硬杀或原生崩）。 |
| **4** | **后台/暂停瞬间死**：`onPause` 之后到 `onResume` 之间被系统冻结/回收；PiP（`isPiPEnabled()=true`）；`onResume → updateWindowAppearance` 的 insets/系统栏调用在 HyperOS + Android 17 上抛异常 | 第 2 个进程确实死在 `paused` 之后；第 3 个进程 52 秒死 | 心跳里已有 `paused` / `stopped` / `resumed` 行，可对齐时间；本轮 `updateWindowAppearance` 已包 try/catch 并会写心跳。PiP 是否关掉属于行为改动，**没动**，等证据。 |
| **5** | **每帧 GDScript 开销**（`_tick_decor_life → _tick_xmas → _xmas_refresh` 每帧遍历 + 排序 + 建字典）→ 掉帧 / 发热 / 耗电，极端时触发系统限流或渲染压力 | "不操作也闪退"、"进港湾半分钟崩两次"（进港湾时装饰最多） | **本轮未改**（不动 main.gd）。它解释不了"秒级直接消失"，但会抬高整机压力、也是 #1 的催化剂。见 §4.2。 |
| **6** | **非内存因素的系统杀**：HyperOS 的"省电 / 自启动 / 后台清理 / 温控"策略、Android 17 新的后台限制 | 秒级被杀、`imp=100` 也拦不住某些 ROM 的激进策略 | 用户侧：设置里把「记忆港湾」的省电策略设成"无限制"、允许自启动，再测一次。若"设完就好" → 就是它。（**成本最低的一条验证，建议下次复现前先做一遍对照。**） |

> 注意：GDScript 侧**不会**"静默崩"——脚本出错是 `SCRIPT ERROR` 打印，不是进程消失。
> 但以前**没人看得到**这些打印，所以本轮把它们落盘成 `trace.log`。

---

## 2. 现在能拿到什么（三层埋点）

| 文件 | 谁写 | 内容 | 能回答什么 |
|---|---|---|---|
| `crash.log` | `GodotApp.CrashLogger`（第一轮） | Java 层 `UncaughtExceptionHandler` 的堆栈 | Java 未捕获异常（这份为空本身也是信息） |
| `heartbeat.log` / `.1` | `GodotApp.Heartbeat`（本轮升级） | **每 10 秒**一行：时间 · `resumed` · `heap=` · `avail=`/`lowmem=` · `imp=` · **`pss=`** · **`native=`**；外加 `session start` / `resumed` / `paused` / `stopped` / `session end (normal)` / `onGodotForceQuit` / `window appearance fail` 这些事件行 | 死前那一刻的状态、死在前台还是后台、是不是正常退出、**native 堆有没有一路涨** |
| **`trace.log`** / `trace.old.log` | **本轮新增**：GDScript autoload `TraceLog` | 引擎/脚本的 `print()`、`push_error`、`push_warning`、`SCRIPT ERROR`（带完整 GDScript 栈）、引擎的 `ERROR:`/`WARNING:`，**每行带时间戳、每行 flush**，>512KB 轮转 | **进程死之前最后一段 GDScript 在干什么**（这也是唯一能在手机上看到 print 的地方） |
| `godot.log` | 引擎自带（`user://logs/godot.log`） | 引擎自己写的 stdout/stderr（有就顺带打包） | trace.log 的冗余备份 |
| **`logcat.txt`** / `logcat_error.txt` | **本轮新增**：`HarborDiag` 在应用内 `Runtime.exec("logcat -d -v time -t 1500")` + `-b crash` | 系统日志里**本 UID** 能看到的部分：`Fatal signal 11 (SIGSEGV)`、`DEBUG`、`libc`、`godot` tag 的 print | **原生崩溃的直接证据**（这是 #1 假设的关键证据）；抓不到时错误原因写在 `logcat_error.txt` |
| `files_listing.txt` | 本轮新增 | `getFilesDir()` / `getExternalFilesDir(null)` 两棵目录树（两层，最多 200 条）+ trace.log 命中路径 | 排查"trace.log 到底写哪儿了 / 是不是根本没写" |
| `device.txt` | 原有 | 机型 / 系统 / App 版本 / 每个文件在不在、多大 / **`trace: 有/无`、`logcat: 已抓取 N 字节`** | 一眼看出哪些抓取物拿到了 |

- 三份都在**应用专属目录**里，连电脑能直接拷，不需要 root；卸载 App 会一起删掉。
- 全部 `try/catch(Throwable)`：任何一项写不进去只会少一行/少一个文件，**绝不影响游戏**，也绝不卡住导出（logcat 有 2.5 秒总预算 + 400KB 上限）。
- 心跳文件 512KB 轮转成 `heartbeat.log.1`；trace 轮转成 `trace.old.log`（各保留"当前 + 上一份"）。

### 2.1 一行长什么样

```
heartbeat.log：
2026-12-20 19:41:25.512 resumed=1 heap=3.1/256.0MB avail=2702MB lowmem=0 imp=100 pss=182.4MB native=41.7MB
2026-12-20 19:40:56.926 resumed=0 heap=3.5/256.0MB avail=2690MB lowmem=0 imp=400 pss=180.1MB native=41.2MB | paused
2026-12-20 19:40:58.101 resumed=0 heap=3.5/256.0MB ... | stopped
2026-12-20 19:41:30.004 resumed=1 ... | onGodotForceQuit: 引擎要求退出

trace.log：
2026-12-20 19:41:12.331 INFO 进港湾：开始建场景
2026-12-20 19:41:14.902 ERROR ...  @ _harbor_updates_check (res://scripts/ui/main.gd:12345)
GDScript backtrace (most recent call first):
    [0] _harbor_updates_check (res://scripts/ui/main.gd:12345)
    [1] _harbor_updates_check (res://scripts/ui/main.gd:12310)
```

**"最后一行之后什么都没有"就是最有价值的信号**：拿 `heartbeat.log` 的最后一行时间 + `trace.log` 的最后一行时间 +
`logcat.txt` 里 `Fatal signal` 的时间对在一起，就能知道"死前最后 3 秒在做什么"。

---

## 3. 本轮落地的改动（已改完，随下次打包生效）

### 3.1 `src/scripts/core/trace_log.gd`（新文件）· `trace_logger.gd`（新文件）· `project.godot`

- `project.godot` 的 `[autoload]` 里**在最前面**加了一项：`TraceLog="*res://scripts/core/trace_log.gd"`。
  只加了这一项，其它导出相关配置没碰。
- **为什么单独一个 `trace_logger.gd`**：`extends Logger` 在解析期就要求这个类存在（Godot 4.5+ 才有）。
  放在单独文件里用 `load()` 动态取 —— 老引擎 load 返回 null，`TraceLog` 安静降级成"只有 `mark()`"，
  不会连带 autoload 解析失败把启动搞坏。
- **实测 4.7.2 的 API（headless 跑出来的，不是猜的）**：
  - `OS.add_logger(logger)` / `OS.remove_logger(logger)` 存在，**返回 void**（不是 bool，写成 `var r = OS.add_logger(...)` 会解析报错）。
  - `Logger` 类存在，两个虚方法签名：
    `_log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace])`
    `_log_message(message: String, error: bool)`
  - `error_type`：`0=ERROR`（push_error）、`1=WARNING`（push_warning）、`2=SCRIPT`（脚本运行时错误）、`3=SHADER`。
    （`Logger.ErrorType` 枚举名是 `ERROR_TYPE_ERROR / WARNING / SCRIPT / SHADER`。）
  - `ScriptBacktrace` 可用的方法：`format()` / `get_language_name()` / `get_frame_count()` / `get_frame_function(i)` /
    `get_frame_file(i)` / `get_frame_line(i)` / `is_empty()` …… **`get_language()` 不存在**（第一版写错了，
    错误又被引擎的递归保护吞掉，所以实测才看得出来）。
  - `_log_message` **能收到** `print()` / `printt()` / `prints()` / `print_rich()`（`error=false`）。
  - ⚠️ **回调里绝对不许 print/push_error**：引擎会走 "While attempting to print an error, another error was
    printed" 的递归保护，消息被吞掉。所以 `trace_logger.gd` 只拼字符串，落盘统一回 `TraceLog._emit()`，
    并且 `_write()` 有重入标记（重入时排队，队列满了就计数丢弃）。
  - ⚠️ **钩子装在 `_init()` 而不是 `_ready()`**：main 场景是在 autoload 之后才加载的，`_ready` 装钩子会漏掉
    "main.tscn / main.gd 加载失败"的那类报错（实测：`main.gd` 解析错误发生在 `_ready` 之前）。改成 `_init()` 后能抓到。
- 落盘细节：`user://trace.log`（Android 上就是 app 私有目录，HarborDiag 会递归找）；**每行 flush**；
  >`512KB` 轮转成 `trace.old.log`；单条消息 >8000 字符截断；全程只用一个文件句柄；任何失败静默。
- 手动打点：`TraceLog.mark("进港湾")`（普通方法，autoload 实例上直接调；**本轮没有往 main.gd 里加打点**，
  见 §9 的"如果要加，加哪儿"）。

### 3.2 `HarborDiag.java`（导出诊断 zip）

- zip 里新增：`trace.log`、`trace.old.log`（在 `ctx.getFilesDir()` 递归两层找，找不到再找 `getExternalFilesDir(null)`；
  都找不到**不报错**，在 `files_listing.txt` 里把两棵目录树列出来）、`godot.log`、`logcat.txt`、`logcat_error.txt`、
  `files_listing.txt`；`device.txt` 补了 `trace: 有/无`、`logcat: 已抓取 N 字节`。
- `logcat.txt`：`logcat -d -v time -t 1500` 一条 + `logcat -d -b crash -v time -t 400` 一条，各带 `===== 命令行 =====` 头。
  独立线程读、stderr 另开线程抽干（防止管道写满卡住子进程）、**两条共用 2.5 秒预算**、正文上限 400KB，
  超时就带走已经读到的部分并 `destroy()` 进程 —— **绝不会卡住导出**。失败原因写 `logcat_error.txt`。
- zip 写入改成"先整段读进内存 → 再 `putNextEntry`/`write`/`closeEntry`"，失败不会留下半截条目把后面的条目弄坏。
- 文件名 / 保存位置（`下载/记忆港湾诊断/`）/ 分享面板逻辑**保持原样**。

### 3.3 `HarborNotify.java`（Java → GDScript 桥接防崩）

`notifier.gd` 里经 `JavaClassWrapper` 调到的**每一个** `public static` 方法都包了 `try/catch(Throwable)` + 返回默认值：
`available()`、`permitted()`、`scheduleAfterDays(double)`、`scheduleAt(long)`、`scheduleWeeklyAt(long,String,String)`、
`nextWeeklyAt(long)`、`nextWeeklyAtStored()`、`nextAt()`、`cancel()`、`showNow(String,String)`、`requestPermission()`、
`setWatch(String,String,String,String,String)`、`scheduleWatchNext(Context)`。
（核对结果：`notifier.gd` 实际调的是前 11 个；`HarborNotify` 里**没有** `cancelAll` / `setConfirmed`，那两个名字只在 GDScript 侧存在。）

- `requestPermission()` 里 `runOnUiThread` 的 lambda 也包了 —— 那是在 UI 线程跑的，抛出去就是未捕获异常。
- `setAlarm(...)`：`catch (SecurityException)` → `catch (Throwable)`，退回 `am.set(...)` 时再包一层 try/catch（连退回都失败只记日志）。

### 3.4 Receiver 最外层兜底

- `HarborAlarmReceiver.onReceive`：原来**没有**最外层 try/catch → 拆成 `onReceive` 兜底 + `handle(...)` 原逻辑。
- `HarborWatchReceiver.onReceive`：`goAsync()` / `getApplicationContext()` / 起线程都在 try 里，失败会 `finish()` 掉 `PendingResult`。
- `HarborBootReceiver.onReceive`：同样加了最外层兜底（原来只有 watch 那一段有 try）。
- 业务逻辑一行没改。

### 3.5 `GodotApp.java`（心跳升级 + 两处防御）

- `PERIOD_MS` 20s → **10s**（"半分钟闪两次"这种，20 秒只能拿到 1~2 个点）。
- 每行新增 **`pss=%.1fMB`**（`ActivityManager.getProcessMemoryInfo(new int[]{Process.myPid()})` →
  `MemoryInfo.getTotalPss()/1024.0`）与 **`native=%.1fMB`**（`Debug.getNativeHeapAllocatedSize()/1048576.0`），各包 try/catch。
  > 为什么重要：Java 堆一直只有 3~12MB，看不出任何东西；**真正会涨的是 native（Godot 引擎 + GL 驱动）**。
- 新增 `onStop()` → 写一行 `stopped`；`onGodotForceQuit` → 先写一行 `onGodotForceQuit: 引擎要求退出` 再走 `super`。
- `updateWindowAppearance`（每次 `onResume` + 主循环起来都跑）包 try/catch，失败写心跳 `window appearance fail: ...`。
- `onDestroy` 的 `session end (normal)`、512KB 轮转、`getExternalFilesDir(null)` 退化到 `getFilesDir()` 都保持原样。

### 3.6 验证记录（本轮）

| 验证 | 结果 |
|---|---|
| `--headless --path src -- --selftest`（APPDATA 指向干净临时目录） | 输出与改动前一致：`SELFTEST roundtrip ok=0 bad=0`，**没有新增报错**；`user://trace.log` 被创建，里面有 `trace start` + 8 行 SELFTEST 打印（见下） |
| 纯启动冒烟 `--headless --path src --quit` | 正常启动 / 退出；`trace.log` 里能看到 `NOTIFIER …` 两行 print |
| autoload 里带 `push_error` / `push_warning` / 故意写一个空引用（在临时探针工程里跑同一份 `trace_log.gd`） | 三种都落盘成 `ERROR` / `WARN` / `SCRIPT` 行，并带完整 GDScript 栈 |
| 轮转（临时探针工程里把上限改成 2KB 灌 300 行） | `trace.old.log` 生成、`trace.log` 只剩最新的；总大小没越界 |
| `javac`（android-36 jar + 给 `Godot`/`GodotActivity`/`androidx`/`BuildConfig` 写的桩） | **全部编译通过**；仅有 2 个既有 deprecation 警告（`PackageInfo.versionCode`、`new URL(String)`）。只加 android.jar 不加桩时，报错全部落在"找不到 Godot/androidx/BuildConfig"这类外部缺失上，没有一条是语法/类型错误 |

`--selftest` 跑出来的 `trace.log`（前几行，原样）：

```
2026-12-20 10:39:05.700 INFO trace start | godot=4.7.2-stable (official) | os=Windows | model=BRB-Z1 | screen=(0, 0)
2026-12-20 10:39:18.386 INFO SELFTEST screen(360,540) -> grid (0, 0)
2026-12-20 10:39:18.402 INFO SELFTEST screen(360,345) -> grid (5, 5)
2026-12-20 10:39:18.417 INFO SELFTEST screen(244,540) -> grid (2, -2)
2026-12-20 10:39:18.433 INFO SELFTEST screen(475,540) -> grid (-2, 2)
2026-12-20 10:39:18.449 INFO SELFTEST screen(244,345) -> grid (6, 3)
2026-12-20 10:39:18.465 INFO SELFTEST cam_size=24.0 rig=(0.0, 0.0, 0.0)
2026-12-20 10:39:18.480 INFO SELFTEST roundtrip ok=0 bad=0
```

> 注：`--selftest` 这个模式本身不会自己退出（`main.gd` 里 selftest 分支没有 `quit()`），所以要靠 `timeout` 收；
> 退出时的 `ERROR: BUG: Unreferenced static string to 0: servers` 是引擎关机的固有输出，改动前就有，与本轮无关。
> 另外：跑验证时正好撞见另一位成员在改 `main.gd`，一度出现 `Parse Error: Function "_commit_note_edit()" not found`，
> 那会儿 `trace.log` 没能记下这条（当时钩子还挂在 `_ready`）—— 这就是后来改成 `_init()` 的原因。

### 3.7 需真机确认（打包后第一件事）

1. `files_listing.txt` 里能不能看到 `trace.log`（在 `getFilesDir()` 下？还是 `files/godot/`？）——
   看到了说明 `user:// == getFilesDir()` 这个假设成立；没看到但 `files_listing.txt` 里有别的线索，按线索改搜索路径。
2. `trace.log` 是不是每行都有时间戳、有没有出现 Android 上的 `print`（比如 `NOTIFIER …`）。
3. `logcat.txt` 有没有内容；没内容就看 `logcat_error.txt` 是"权限不足"还是"命令不存在"。
4. `heartbeat.log` 里有没有 `pss=` / `native=` / `stopped` / `onGodotForceQuit` 这几列/几种行。
5. 如果加固后**不再闪退**，那 §1.2 的 #2（JNI 异常）就基本坐实了 —— 记得回来说一声。

---

## 4. 代码审读：仍列在嫌疑清单里的

### 4.1 Android / Java 侧

| 路径 | 周期 | 说明 / 嫌疑点 | 本轮处理 |
|---|---|---|---|
| `GodotApp.isPiPEnabled() = true` | 切后台/回前台时系统会走 PiP 判断 | 引擎模板里画中画开关。PiP 切换会走一次 surface / 尺寸变化；机型 PiP 行为异常时表现就是"没有操作就没了" | **没动**（改它属于行为变更，等证据）。要二分时把它改成 `false` 重打一版即可。 |
| `onResume → updateWindowAppearance`（`enableImmersiveMode`/`enableEdgeToEdge`/`setSystemBarsAppearance`） | 每次回前台 + 主循环起来 | 系统栏 / insets 调用在个别 ROM 上会抛 `IllegalStateException` 之类 | 已包 try/catch + 失败写心跳一行（不再能把进程带走） |
| `onGodotForceQuit` | 引擎要求退出时 | **不会有 crash.log** | 已加心跳事件行，事后能分清"引擎要退"还是"被硬杀" |
| `HarborAlarmReceiver` + `HarborNotify.scheduleAt` | 每天 1 次 | `RTC_WAKEUP` 精确闹钟（没权限降级模糊）。到点在 `onReceive`（主线程）里发通知 | 已包最外层 try/catch；`setAlarm` 放宽到 catch Throwable |
| `HarborWatchReceiver` + `HarborNotify.setWatch` | 15 分钟 1 次 | `goAsync()` + 自建线程做 `HttpURLConnection`（连接/读超时各 6 秒）+ JSON。**唯一在后台线程做网络 + JSON 的 Java 路径** | 已包最外层 try/catch + `PendingResult.finish()` 必走 |
| `HarborBootReceiver` | 开机 1 次 | 补排 watch / 周报 / 每日 | 已包最外层 try/catch |
| `HarborNotify.*`（被 `JavaClassWrapper` 反射调用） | 启动、落库、换港湾时 | **Java 异常穿过 JNI 会直接 abort 原生进程**，且 crash.log 收不到 | 已全部 try/catch(Throwable)（§3.3） |
| `HarborPicker.onActivityResult` | 只有选图时 | 与"无操作闪退"无关 | 未动 |
| `GodotApp.onCreate` 里的 `SplashScreen.installSplashScreen` / `EdgeToEdge.enable` | 启动 1 次 | 模板代码，Android 17 上未见已知问题 | 未动（Embedding 风险，先看 trace/logcat） |

### 4.2 GDScript 侧每帧开销（**只记录，本轮未改 main.gd**）

| 路径 | 周期 | 事实（读代码得到） |
|---|---|---|
| `_tick_decor_life → _tick_xmas → _xmas_refresh()` | **每帧** | 每帧做：`_xmas_cells()`（`for g in city.decors` 全表扫一遍 + `sort_custom(lambda)`）、每棵树 `community.decor_key()` + `community.xmas_tree()`（字典取/建）、再 `_xmas_sync_beacons(cells)`（每帧新建一个 `want` 字典、再走一遍 `_xmas_beacons.keys()`）。`Time.get_unix_time_from_system()` 每帧两次。**"没人操作也在忙"最热的一条**：纯 CPU + GDScript 对象抖动。 |
| `_tick_xmas → _xmas_blink_beacons()` | 每帧 | 只在 `_xmas_beacons` 非空时干活（平时通常是空的）。 |
| `_ped_positions()` | 每帧 | 建一个 `Array` 喂 `_cars.tick`。小，但同属每帧分配。 |
| `_tick_sky` | 30 秒对一次表 | 低危。 |
| `WEATHER.want_refresh() → refresh_auto()` | 1800 秒 | HTTPS 到 `ipwho.is` / `open-meteo.com`，超时 9 秒。**"开飞行模式也闪退"说明不是它**（飞行模式下这两个请求会直接失败），但飞行模式仍崩这条同时也说明闪退与网络无关。 |
| `_harbor_updates_check()` | 30 秒（`HarborUpdatesBeat`） | 本机名单里的共建城逐座 `GET /updates`；名单空 / 已在共建城里就早退；配置了手机端还会调 `NOTIFIER.harbor_watch(...)` 重排 15 分钟轮询。**"不操作时唯一的 30 秒活"**，也是 #2（JNI）最可能被触发的入口之一。 |
| `_sync_timer`（共建心跳） | 4 秒（共享城）/ 0.25 秒（联机开局） | 只在 `ACCOUNT.mode == "shared"` 时启动；私人港湾里是停的。 |

**如果 #1/#2 都排除了、还要继续降负载**，优先做（都不在 main.gd 之外加复杂度，但**属于行为改动，等数据**）：
`_xmas_refresh` 加"集合没变就早退"的脏标记（`_rebuild` / 装饰变动时置脏），把每帧扫描降成"变化时 / 每 5 秒一次"。

---

## 5. 下次复现：请用户这样做（按顺序，成本从低到高）

**A. 先做一次"系统设置对照"（30 秒，最便宜的排除法）**
设置 → 应用 → 记忆港湾 → 省电策略 / 后台：改成「无限制」+ 允许自启动（HyperOS 在「电池 → 应用智能省电」里）。
再打开 App 呆 2 分钟不动。**如果不崩了 → 就是 ROM 的后台清理策略**（§1.2 #6），问题从"代码"变成"引导用户设白名单"。

**B. 记下三件事（一句话就够）**
1. 从「点图标」到「消失」大概几秒？
2. 消失时人在：就在港湾里没动 / 刚进港湾 / 刚切出去 / 锁屏放着 / 在别的 App 里？
3. 是"整个 App 没了（回到桌面）"，还是"黑屏/闪一下回到桌面"？（后者更像原生崩 + 驱动重置）

**C. 崩完**重新打开 App → 设置里的「导出诊断日志」→ 微信发回来。zip 里现在应该有：
`crash.log`（可能为空/不存在就是没抓到）、`heartbeat.log`、`trace.log`、`logcat.txt`（或 `logcat_error.txt`）、
`files_listing.txt`、`device.txt`、可能还有 `godot.log` / `trace.old.log` / `heartbeat.log.1`。
**zip 里文件全发回来，别挑。**

**D. 如果方便插电脑**（最强证据，一次就够）：
手机开「开发者选项 → USB 调试」→ 连电脑 → 复现一次闪退 → 然后执行 §6 的命令。

---

## 6. 有 USB 时：adb 命令（拿到 tombstone 级别证据）

```bash
# 1) 先看设备认没认到（红米要额外开「USB 安装 / USB 调试(安全设置)」）
adb devices -l

# 2) 崩一次之后，把崩溃缓冲区整份拉出来（最关键的一条）
adb logcat -d -b crash -v time > crash_buf.txt
adb logcat -d -b main -b system -v time > main_sys.txt

# 3) 直接在输出里搜关键字（大小写不敏感）
#    Fatal signal / SIGSEGV / SIGABRT / SIGILL / backtrace / tombstone / godot / DEBUG / art / libc
grep -n -i -E "fatal signal|sigsegv|sigabrt|sigill|backtrace|tombstone|godot|DEBUG" *.txt

# 4) 实时盯着复现一遍（最有用：崩的瞬间所有行都在）
adb logcat -b all -v time | grep -i -E "fatal signal|sigsegv|sigabrt|godot|harbor|AndroidRuntime|DEBUG"

# 5) 还想要内核/tombstone 级：拉一份 bugreport（几分钟，文件很大）
adb bugreport bugreport.zip      # 里面搜 tombstones/ 目录、SYSTEM LOG、EVENT LOG

# 6) 顺手看一眼内存（确认 native 有没有涨）
adb shell dumpsys meminfo com.pengchengai.memoryharbor | head -40

# 7) 应用私有目录里的日志（debug 包且 debuggable 时可以 run-as）
adb shell run-as com.pengchengai.memoryharbor ls -l files/
adb exec-out run-as com.pengchengai.memoryharbor cat files/trace.log > trace.log
```

判读：
- `Fatal signal 11 (SIGSEGV)` + `pid=…` + `>>> com.pengchengai.memoryharbor <<<` → **#1 原生崩溃**，看它下面
  的 `backtrace:`（哪条 .so：`libgodot_android.so` = 引擎；`libGLESv3_*.so` / `vulkan.*` = 驱动；
  自己的 `.so` = 代码；`libc.so` 的 `abort` 通常是 C++ 异常/断言）。
- `AndroidRuntime: FATAL EXCEPTION` → Java 层异常（那 `crash.log` 也该有）。
- 只有 `Killing … (xxx)` / `lowmemorykiller` / `ActivityManager: Process … has died` → 系统杀（回到 §1.2 #6）。
- `libgodot_android.so` 里 `abort` 消息带 `JNI DETECTED ERROR` / `Exception` → 就是 **#2 桥接**。

---

## 7. 拿到数据后的决策树

```
先看 zip 里有哪些文件
├─ logcat.txt 里有 "Fatal signal / SIGSEGV / SIGABRT"
│    → #1 原生崩溃。看 backtrace 落在哪个 .so：
│       · 驱动/GL（libGLESv3_* / vulkan / libEGL）→ 试着切渲染后端 / 关 PiP / 降 shader 量
│       · libgodot_android.so → 看 trace.log 最后一行（死前在跑什么），
│         有 "JNI" / "Exception" → 就是 #2（本轮已加固，确认是否复现）
│       · 没有可用 backtrace → 把 trace.log 最后 30 行 + heartbeat 最后 5 行一起看
├─ logcat.txt 是空的（看 logcat_error.txt）
│    → heartbeat 新列顶上：对比 dead 前 10~60 秒的 pss= / native=
│       · pss 或 native 一路爬（10 分钟涨 >50MB 不回落）→ 内存/泄漏（见 §4.2 每帧分配 + native 资源）
│       · 平稳 → 看 heartbeat 最后一行是什么事件：
│           · 最后是 paused / stopped → 死后台：#4（PiP/后台清理）或 #6（ROM 策略）
│           · 最后是 onGodotForceQuit → #3（引擎自己退出）：看 trace.log 最后 30 行
│           · 最后是普通心跳（resumed=1）→ 原生崩或系统硬杀，回到 logcat / 用户侧省电对照
└─ trace.log 最后几行是 SCRIPT ERROR / push_error
     → GDScript 侧出错导致的状态异常（一般是逻辑 bug，不是进程消失的原因）
```

**每一步都要顺手做两件事**：把 `heartbeat.log` 最后 5 行和 `trace.log` 最后 30 行贴在结论里（**这就是本次排查要的证据**）；
时间戳三份日志用同样的 `HH:mm:ss.SSS` 口径，能直接对。

---

## 8. 本轮**没做**的事（等数据，避免盲改）

- `_xmas_refresh` 每帧扫描改脏标记（§4.2）。
- `isPiPEnabled()` 改 `false`（要重打一版做对照，属于行为变更）。
- `main.gd` 里加 `TraceLog.mark(...)` 打点（本轮为了不和另一位成员的改动冲突，一行都没往 main.gd 里加）。
  如果要加，最值的三处（**改动量各 1 行**，等主理人排期）：
  ```gdscript
  # 1) 进港湾 / 换场景的入口（_ready 或 _switch_scene 里）
  TraceLog.mark("进港湾 page=%s" % str(_page))
  # 2) 每 30 秒的共建更新检查开头
  TraceLog.mark("harbor_updates_check n=%d" % _harbor_names.size())
  # 3) 通知排程前后（唯一会被 JNI 加固覆盖的地方，看它是不是死前最后一步）
  TraceLog.mark("notifier schedule_watch -> %s" % city)
  ```
- 关掉 `_harbor_updates_check`（30 秒）或 `WEATHER` 自动刷新的"二分版本"（要出一版专用 APK，等前面几步没结论再做）。

---

## 9. 结论（2026-12-20 傍晚 · 两份新诊断已确诊）

诊断包：`记忆港湾诊断_20261220_171206.zip`、`记忆港湾诊断_20261220_173329.zip`（同一台红米 K90 / Android 17，APK 1.0.0）。
两份 `logcat.txt` 都抓到了**原生层崩溃**——证实 §1.2 的 #1，同时基本排除 #2（JNI 桥接）/ #3（引擎要求退出）/ #4（后台瞬间死）/ #6（ROM 杀进程）作为主因：

```
Fatal signal 11 (SIGSEGV), code 2 (SEGV_ACCERR), fault addr 0xb4000077…
backtrace:
  #00 pc … libgodot_android.so
  #01 pc … libwilhelm.so   AudioTrackCallback::onMoreData(...)
  #02 pc … libaudioclient.so AudioTrack::processAudioBuffer(...)
  #03 pc … libaudioclient.so AudioTrackThread::threadLoop(...)
Cause: possible buffer overflow accessing after secondary allocation
```

- 崩溃线程全部是 **`AudioTrack`**（Android 音频输出线程）；`crash.log` 为空（原生崩，Java 抓不到）；
  心跳里没有 `onGodotForceQuit`，也没有 OOM 迹象（`lowmem=0`）。
- 出现时刻：`12-19 19:41:55 / 21:09:19`、`12-20 12:13:07 / 17:10:33 / 17:11:53 / 17:29:35 / 17:30:26 / 17:32:01`。
- 与开始时刻的间隔：每次 `session start` 之后约 **48 秒** —— 正好是 BGM `bgm_calm.wav` 的时长（48.0 秒，2 声道 / 16-bit / 44100Hz）。
- `trace.log` 里只有 `trace start` 与 `[HarborSync] 网络出错（result=13）`；后者是崩溃 / 切后台时连接被断，**不是原因**。

**根因**：`src/scripts/core/music.gd` 用了 Godot 的**原生 WAV 循环**（`AudioStreamWAV.loop_mode = LOOP_FORWARD` + `loop_end`）。
音频线程在循环跨过 48 秒结尾时，在 `libgodot_android.so` 的 `AudioTrackCallback::onMoreData` 里读到缓冲区之外 → SIGSEGV。
只有 48 秒的 BGM 是循环播放的，广场 / 事件短音效不循环，所以表现成"约 48 秒后必崩（或退后台音频还在跑时崩）"。

**修复（`src/scripts/core/music.gd`，2026-12-20 傍晚已改，随本轮 APK 发布）**：
- 不再设原生循环：启动 BGM 时把 `AudioStreamWAV` duplicate 一份，`loop_mode = AudioStreamWAV.LOOP_DISABLED`；
- 改为 `_bgm.finished.connect(_on_bgm_finished)` → `call_deferred("_replay_bgm")`，在**主线程**重新 `play()`
  （跨过结尾的那一瞬间音频已停，不会在 `onMoreData` 里越界）；
- `fanfare()`（短音效、一次性）与 `set_enabled()` 不变。

**验证**：装新 `记忆港湾-手机版.apk` 后，在"不操作、等 1~3 分钟"和"切后台一段时间"两种场景下复测；
不再闪退即闭环。如果仍闪退，再导出诊断，按 §7 决策树看新的 `logcat.txt`（重点看是否还是 `AudioTrack`）。
