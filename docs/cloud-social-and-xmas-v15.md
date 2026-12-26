# v15（12-24）：个人页蓝纸条精简、小任务卡去掉搬家 / 拆掉、用户版独立打包

## 一、这一版改了什么

### 1. 底栏「小任务」弹窗：去掉「搬家 / 拆掉」
- `_garden_talk(g, tasks_only=false)` / `_garden_offer(g, tasks_only=false)`：底栏 `_open_garden_tasks()` 传 `tasks_only=true`，弹出的花园卡片只剩「请它指路（10 点）」；直接点城里的花园仍走 `tasks_only=false`（指路 / 搬家 / 拆掉三颗都在，顶上浮条收进卡片）。首次听花园四句话的流程不变。
- `_ask_choices` 其余样式 / 行为未改（蓝便签按钮 + 算了）。

### 2. 个人页底部按钮
- **删掉两颗**：「试一条提醒」「导出诊断日志」整行连同说明注释一起移除（`_notify_test` / `_export_diag_logs` 函数保留，不影响其它调用 / 诊断能力）。
- **全做蓝色纸条**：`☁ 云同步 · 绑定手机号`（原本就是 `_mini_cloud_btn` 蓝纸条）、`✉ 给作者反馈` 与 `‹ 回上一步` 从 `_ghost_btn` 改为 `_blue_note_btn(..., 8)`。
- 现在个人页底部只剩两行：`云同步 ｜ 给作者反馈`（两格等宽）+ 居中的 `‹ 回上一步`。
- 帮助页隐私守则第 6 条从「撤销本机账号、导出诊断日志」改为「管理本机账号」，不再提及已移除的按钮。

### 3. 用户版与开发版分开（先不替换旧版本）
- `tools/build_all.sh`：输出目录改为 `OUT="${OUT_DIR:-D:/memory-harbor/dist}"`，默认行为不变。
- **开发版（旧版 v14，原样不动）**：
  - `dist/记忆港湾-手机版.apk`、`dist/记忆港湾-电脑版.exe`、`dist/web/`（12-24 09:31 产物）
  - 桌面旧文件 `桌面/记忆港湾-手机版.apk`、`桌面/记忆港湾-电脑版.exe` 未覆盖
  - 旧网页链接 `https://memory-harbor.app.workbuddy.host/?sharecode=QQ54GYUQOV` 仍指向 `pack-202612240932.pck`
- **用户版（新版 v15，独立目录 / 独立链接）**：
  - `dist-user/记忆港湾-手机版.apk`（98.8 MB）、`dist-user/记忆港湾-电脑版.exe`（126.8 MB）
  - 桌面新文件夹 `桌面/记忆港湾-用户版/` 内同样两份
  - 新网页链接：`https://memory-harbor-user.app.workbuddy.host/?sharecode=QUKGI24RJI`（`mainPack = pack-202612240958.pck`，服务端仍是 v13，无接口改动）

## 二、测试
| 命令 | 结果 |
| --- | --- |
| `--tasktest` | `bad=[]`（新增：小任务卡按钮无搬家/拆掉且有请它指路；个人页旧两颗工具按钮不存在；云同步/给作者反馈/回上一步均为 `StyleBoxTexture` 蓝纸条） |
| `--coachtest` | `ok []` |
| `--tourtest` | `ok []` |
| `--festivaltest` | `ok []` |
| `--welcometest` | `ok []` |
