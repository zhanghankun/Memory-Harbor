# 《记忆港湾》云共享部署方案（发布 / 运维侧）

> 负责人：路远行（release-ops-lead）　适用版本：服务端 v8（`server/harbor_server.py`，2026-12-18）＋现有三端客户端
> 目标：把“共建港湾”从「一台 Windows 电脑 + 同一 WiFi」变成「任何网络下的真云共享」。
> 性质：方案与操作手册（**未改任何代码、未动现有 `harbor.db`、未启动任何新服务**）。涉及上线、迁移、改回的高影响动作，均需**用户拍板**后执行。

---

## 0. 一句话结论（TL;DR）

- **目标方案选 A：自建轻量云主机 + 域名 + Caddy 自动 HTTPS 反代到 `127.0.0.1:8099`，把现网 `harbor.db` 迁过去。** 服务端不启用 TLS、客户端不用改代码（已确认支持 `https://`），成本量级约 **¥30–110/月**（含域名折算、以官网为准，促销另算）。
- **想今天就能异地访问**：先上 **B（Cloudflare Tunnel 或 Tailscale）** 过渡，零服务器成本；但依赖家里那台电脑常开、断电断网就掉线，**不建议长期停在这一步**。
- **C（Supabase / Firebase / 云开发）** 免运维但要把同步层重写，改动大、有锁定与费用风险，**一期不做**。
- **最大风险不在服务器，而在鉴权**：服务端**没有密码/Token**，且公网看板 `/` 与 `/stats.json` 会列出**全部港湾代号、成员名、心事数**；知道代号就能读/写/删。上线前必须让用户明确接受，或先采用本文第 5 节的不改代码临时加固，并尽快排期做共享口令/Token（需小改服务端 + 客户端）。

### 待用户拍板（执行前必须确认）

1. 走 A 还是先 B 过渡？A 选**中国大陆**（需 ICP 备案，约 1–3 周，延迟低）还是**中国香港/新加坡**（免备案，延迟较高，首次探测 1.6 秒可能偶发超时）？
2. 域名用哪个、由谁实名/解析？是否接受每年域名费用与续费价？
3. 公网暴露的鉴权风险：先接受「无鉴权 + 屏蔽看板 + 限流」上线，还是**先加共享 Token 再上线**（需要排工程小改）？
4. 切换时间窗：通知所有成员同一时间把地址换成 `https://域名`，切完停掉旧 Windows 服务（避免双库分叉）。
5. 备份策略：同机保留 14 天是否够？是否需要异地（对象存储 / 另一台机器）备份。

---

## 1. 现状梳理（已核对代码与现网只读数据）

| 项 | 现状 | 依据 |
|---|---|---|
| 服务端 | 单文件 `server/harbor_server.py`（v8，94,709 字节），纯 Python 标准库（`ThreadingHTTPServer` + `sqlite3` 等），**零第三方依赖、无 TLS、无账号体系** | 文件头注释、`VERSION = "8"` |
| 运行位置 | 一台 Windows 电脑，当前监听 `0.0.0.0:8099`（真正常用端口；脚本默认是 8000，启动参数/防火墙放行不同） | 现网 `/stats.json`：`listen.port=8099`、`uptime≈16h`；`allow_firewall.bat` 放行 8000/8099 |
| 访问方式 | 客户端在「共建港湾 → 服务器地址」填 `http://IP:8099`；同一 WiFi 下通过内网 IP `10.2.74.85` 连接。客户端会先探 `/health`（超时 1.6 秒），填的是 `https://` 也会用，且会自动尝试 8000/8099 与 `127.0.0.1` 兜底 | `src/scripts/core/harbor_sync.gd`、`src/scripts/ui/main.gd` `_sync_url_candidates` / `_sync_discover` |
| 数据 | 全量数据在 `server/harbor.db`（SQLite，WAL 模式，每线程一连接）。本次读取时：**4 座城 / 6 位成员 / 8 条心事 / 8 个格子**；`harbor.db` 76 KB + `harbor.db-wal` 567 KB ≈ **643 KB**（`/stats.json` 报 658,776 字节，即 db+wal）。数据量极小，单机 SQLite 绰绰有余 | 只读 `GET http://127.0.0.1:8099/stats.json`；`db_size()` 统计 db+wal |
| 同步协议 | JSON over HTTP：`/create`、`/join`、`/pull?city=&since=&name=`、`/push`、`/updates`、`/chat`、`/points`、`/avatar` 等；`seq` 单调水位，客户端只拉增量 | `server/README.md`、`harbor_server.py` 路由 |
| 实时性 | 游戏前台：**每 4 秒 `pull` 一次**（同时报到在线，45 秒内有报到算在线）；写心事立刻 `push`。电脑/前台每 30 秒查 `/updates`；安卓退后台由原生 `HarborWatchReceiver` 每 **15 分钟** `GET /updates`（`AlarmManager` requestCode 4103）。**无 WebSocket / SSE / 服务端推送** | `docs/notify-and-realtime.md`、`HarborNotify.java`、`HarborWatchReceiver.java` |
| 身份与鉴权 | **没有密码 / Token / 会话**。身份 = 用户自己填的昵称；6 位港湾代号（`23456789ABCDEFGHJKLMNPQRSTUVWXYZ`，32⁶≈10.7 亿）只是“城 ID”，**不是密钥**；`/delete` 只校验请求里的 `name` 是否等于建城人 `by`，而 `name` 可任意伪造 | `server/README.md`「安全说明」、`harbor_server.py` 各接口 |
| 暴露面 | `GET /` 看板与 `GET /stats.json` **列出所有港湾的代号、城名、成员名、心事数**；CORS 为 `Access-Control-Allow-Origin: *`；`/push` 单次最多 4 MB；无请求限流 | `api_dashboard` / `api_stats` / `_cors` |
| 客户端对 HTTPS 的兼容 | **原生三端已兼容**：`HarborSync.configure()` 接受 `http://` 或 `https://`（仅在无协议头时补 `http://`）；安卓 `HttpURLConnection` 支持 https（Manifest 目前 `usesCleartextTraffic="true"` 是局域网遗留，仍兼容 https）；**网页版**是 https 页面，过去连 `http://` 局域网地址会被浏览器混合内容拦截，换了 https 域名后**反而顺畅** | `harbor_sync.gd`、`main.gd`、`AndroidManifest.xml`、`server/README.md`「Web 版的一个坑」 |
| 已知小瑕疵（不影响本次迁移） | 二维码内容硬编码 `http://<Host>/j?c=...`（`qr_content_for()`），公网走 HTTPS 后扫码会先到 http 再由 Caddy 308 跳到 https，能用；`/stats.json` 里 `listen.url` 也固定显示 `http://`。若要二维码直接是 https，需后续一行小改 | `qr_content_for()`、`api_stats()` |

### 1.1 风险标注（现状 → 公网）

> 以下为**风险告知**，不是替用户做决定。上线即等于把“局域网测试版”直接暴露到公网，README 的原文是「**不是**可以放到公网的产品」。

1. **无鉴权 + 代号可被看板枚举（高）**：公网打开 `https://域名/` 或 `/stats.json` 就能拿到全部港湾代号与成员名；拿到代号后可 `GET /pull?since=0` 读全部心事、`POST /push` 灌垃圾、按发起人昵称伪造 `name` 调 `POST /delete` 删港湾。
2. **昵称即身份（高）**：任何人可冒充任何成员（包括发起人）发言、删城；没有审计与追责依据。
3. **明文与抓包（中 → 迁移后消除）**：现网是 HTTP 明文；走 A + HTTPS 后传输层加密，但服务器本地与备份文件仍是明文存储（磁盘/备份权限要管好）。
4. **拒绝服务与滥用（中）**：无限流、每请求一线程、单次 4 MB；公网可被刷请求拖慢或占满带宽。
5. **单点与数据丢失（中）**：现在只有手工备份副本，无自动备份；服务跑在一台家用 Windows 上，断电/重装/硬盘坏即丢全部心事。
6. **隐私内容（高）**：心事属于个人文本/可能有图片与真实姓名，一旦被爬取或删库影响很直接；建议用户在群里明确告知每一位成员“内容将存在云上、谁能访问、如何退出/删除”。

---

## 2. 方案对比

### 2.1 决策矩阵

| 维度 | **A. 自建云主机（推荐）** | **B. 内网穿透 / 组网** | **C. 托管 BaaS** |
|---|---|---|---|
| 典型形态 | 轻量应用服务器 2 核 2G/2 核 4G + 域名 + Caddy HTTPS 反代 `127.0.0.1:8099` | Cloudflare Tunnel / Tailscale / ZeroTier（frp 需公网 VPS，归为 A 的变体） | Supabase / Firebase / 微信云开发 |
| 服务器成本（量级估算，以官网为准） | **¥30–110/月**（服务器 ¥30–100 + 域名约 ¥6–9/月；证书 ¥0）；新客促销可能 ¥99/年量级 | **¥0**（Cloudflare Tunnel / Tailscale 个人免费额度；域名另计，可选） | 免费档 ¥0 但可能休眠/限额；付费约 $25/月起（≈¥180+/月） |
| 延迟（中国大陆访问） | 大陆服务器 10–40 ms；香港 30–60 ms；新加坡 50–100 ms | Tailscale 直连通常 20–80 ms；Cloudflare Tunnel 免费版大陆无节点，常走港/日/美西，100–300 ms 且波动 | 视服务商区域，境外为主 100–300 ms |
| 是否需要 ICP 备案 | **大陆服务器：必须**（域名实名 + ICP 备案，通常 1–3 周，未备案会被云商拦截 80/443）；**香港/海外：免备案** | **一般不需要**（无大陆服务器）；域名实名与跨境链路需自行确认 | 境外服务通常免 ICP；数据出境与合规需评估 |
| 运维难度 | 中：一次性按本文命令装好即可，之后只有备份/升级/看日志 | 低：装个客户端/跑一条命令；但受家里电脑、网络、睡眠策略影响 | 低（免运维）但**开发改造量大** |
| 是否需要改代码 | **否**（现有三端与 v8 服务端可直接用；可选小改二维码 https、加 Token） | **否**（Cloudflare Tunnel 可给 https 域名，三端通吃；Tailscale 给的是 http 私网地址，**网页版会混合内容拦截**） | **是**：`HarborSync` 与同步协议要重写，数据模型/鉴权/迁移全动 |
| 可靠性 / 可用性 | 高：云商 24/7，systemd 自启，重启自动恢复 | 中：家里主机必须常开；断电、欠费、系统更新重启、ISP 公网质量都会掉线 | 中高（平台 SLA），但免费档会休眠、限额、接口/定价易变 |
| 扩展性 | 够用：几十到几百人、数据 < 几百 MB 都无压力；未来可加 Token/限流/监控 | 适合 3–10 个熟人临时用 | 适合做产品化，但需重写 |
| 数据主权 | 高：一个 SQLite 文件 + 自己备份 | 中：Cloudflare 终止 TLS 但明文到本机；Tailscale 端到端加密 | 低：托管在别人数据库里 |
| 适合 | **长期正式使用（推荐）** | **今天就能上的过渡 / 小圈子** | 用户量变大、想要账号体系时再议 |

### 2.2 A. 自建云主机（推荐）

**架构**：`客户端 ──HTTPS(443, Caddy 自动证书)──▶ 云主机 Caddy ──HTTP(127.0.0.1:8099)──▶ harbor_server.py ──▶ /var/lib/memory-harbor/harbor.db`

- 服务端只监听 `127.0.0.1:8099`，**不直接暴露 8000/8099**；公网只开 443（以及 80 仅用于 ACME 证书与 http→https 跳转，可由 Caddy 自动处理）。
- 代码放 `/opt/memory-harbor/server/`（root 所有、只读），数据放 `/var/lib/memory-harbor/`（专用低权限用户 `memoryharbor` 所有），升级 = 换一个 py 文件 + `systemctl restart`。
- 选**中国大陆轻量**：低延迟、需要备案；选**中国香港/新加坡轻量**：免备案、延迟略高。注意客户端首次探测超时只有 **1.6 秒**（`_sync_probe_ready().timeout = 1.6`），跨境链路抖动时首次可能报“没找到服务器”，重试即可；不能接受偶发首连失败则优先国内 + 备案或香港。
- 安全组/防火墙：入站只保留 `22`（最好限制来源 IP）、`80`、`443`；`8000/8099` 一律不对外。**只开 443 不开 80** 也可以，但 Let's Encrypt 的 HTTP-01 挑战与 http→https 跳转需要 80（或改用 DNS-01，需域名服务商 API，配置更复杂），所以默认同时开 80/443。

### 2.3 B. 内网穿透 / 组网（零成本过渡）

**B1. Cloudflare Tunnel（最像“云共享”的过渡）**
- 已有域名并托管到 Cloudflare 时，能给出 `https://harbor.你的域名`，**无需公网 IP、无需端口映射、证书自动**；客户端直接填这个地址，三端都通，网页版也不会混合内容。
- 代价：家里电脑必须开机不休眠、Cloudflare 必须保持运行；Cloudflare 免费版在大陆访问速度不稳定；断网/断电即掉线；数据仍落在家里电脑上。
- 参考步骤（Windows）：
  ```powershell
  winget install --id Cloudflare.cloudflared
  cloudflared tunnel login
  cloudflared tunnel create memory-harbor
  cloudflared tunnel route dns memory-harbor harbor.example.com
  ```
  `%USERPROFILE%\.cloudflared\config.yml`：
  ```yaml
  tunnel: <TUNNEL-UUID>
  credentials-file: C:\Users\<你>\.cloudflared\<TUNNEL-UUID>.json
  ingress:
    - hostname: harbor.example.com
      service: http://127.0.0.1:8099
    - service: http_status:404
  ```
  运行 `cloudflared tunnel run memory-harbor`；长期使用需按 Cloudflare 官方文档把 cloudflared 注册为开机服务（命令/路径以当期官方文档为准）。**临时 `trycloudflare.com` 随机域名重启就变，只适合演示，不要发给好友长期用。**
- 是否需要备案：通常不需要（无大陆服务器，流量由境外 Cloudflare 边缘回源），以服务商/当地要求为准。

**B2. Tailscale / ZeroTier（零域名、零成本，仅原生端）**
- 家里电脑和每个人手机/电脑都装 Tailscale 并加入同一个 tailnet（免费额度以官网当期为准，个人用通常 3 用户/100 设备量级）。
- 服务器地址填 `http://100.x.y.z:8099`（或 MagicDNS 主机名）。端到端加密、低延迟直连；家里电脑不暴露任何公网端口。
- 局限：**网页版不可用**（https 页面请求 http 私网地址触发 mixed content）；每位好友都要装并登录 VPN；安卓后台 `HarborWatchReceiver` 依赖 VPN 常驻、部分厂商省电策略可能杀后台；宿主电脑仍需常开。

**B3. frp / 自建端口转发**
- 需要一台有公网 IP 的服务器（成本≈A），还要自己维护 TLS 与鉴权，复杂度高于 A，**除非已有现成 VPS，否则不建议**。

### 2.4 C. 托管 BaaS / 云开发（不推荐一期）

Supabase / Firebase / 微信云开发能免去服务器运维，但当前客户端是“HTTP 拉取 `seq` 增量 + 单个 SQLite 文件”的模型：换 BaaS 要重写 `HarborSync`、服务端所有接口逻辑、鉴权、离线通知链接、二维码与看板，改动量远大于方案 A；且免费档常休眠、额度/定价说变就变，数据在第三方。**结论：现在不做；等用户量到几百人、需要正式账号体系时再评估。**

### 2.5 推荐路线

1. **目标形态：A**（大陆轻量 + 备案，或香港/新加坡轻量免备案 + 域名 + Caddy）。理由：真正的 24/7 云共享，不依赖任何人的家用电脑；**服务端零改动、客户端零改动**，只迁一个 `harbor.db`；数据主权和备份完全在自己手里；成本可控。
2. **过渡：B1（已有域名）或 B2（没域名、只给原生端）**。在买服务器/等备案期间先把异地访问打通，第 3 节的迁移步骤可直接复用（只是把“云主机”换成家里电脑 + cloudflared）。
3. **不建议长期停留在 B**：家用机断电/休眠/重装、校园网或家宽整晚不稳定，都会让“云共享”名不副实；也没有真正的 SLA 与自动备份。
4. **A 上线前后置条件**：先处理第 5 节的鉴权/看板暴露问题（至少屏蔽公网看板并接受残余风险，或先做共享 Token 再公开）。

---

## 3. 迁移步骤（可照做）

> 总原则：**快照一次、单点写入、一刀切换**。
> - 现网服务正在运行且是 WAL 模式，**备份必须用 SQLite 在线备份（`.backup` / Python `Connection.backup()`），或先停服务再拷**；直接拷 `harbor.db` 会漏掉 `-wal` 里的最近写入。
> - 切换后**不要新旧两套同时对外提供服务**（两个库会分叉，事后合不回去）。全员换到新地址并确认后，停掉旧 Windows 服务（保留备份即可）。
> - 不要对正式库跑 `smoke_test.py`：它会留下「冒烟测试城」等测试数据；要测请用临时实例（`--db /tmp/smoke.db --port 8098`）。

### 3.1 第 0 步：现网基线 + 不停服快照（Windows，Git Bash）

```bash
cd /d/memory-harbor/server

# 1) 记下基线（和后面云端数据对比用）
curl -s http://127.0.0.1:8099/stats.json | py -3 -m json.tool | head -40
# 期望看到：version "8"；totals 约 {"cities":4,"members":6,"notes":8,"cells":8}；db.path 指向 D:\memory-harbor\server\harbor.db

# 2) 用 SQLite 在线备份 API 做一致性快照（服务不用停；会自动包含 WAL 里未落盘的内容）
STAMP=$(date +%Y%m%d-%H%M)
py -3 -c "import sqlite3,sys; s=sqlite3.connect('harbor.db', timeout=10); d=sqlite3.connect(sys.argv[1]); s.backup(d); d.close(); s.close(); print('snapshot ->', sys.argv[1])" "harbor-snap-$STAMP.db"

# 3) 校验快照：完整性与条数（应与上一步 /stats.json 的 totals 一致）
py -3 -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); print('integrity:', c.execute('PRAGMA integrity_check').fetchone()[0]); print('counts(cities,members,notes,cells):', c.execute('select (select count(*) from cities),(select count(*) from members),(select count(*) from notes where deleted=0),(select count(*) from cells where deleted=0)').fetchone())" "harbor-snap-$STAMP.db"
```

> 如果选择“停服务冷备”也合法：正常 Ctrl+C 停服务时 `main()` 的 `finally` 会执行 `PRAGMA wal_checkpoint(TRUNCATE)`，停完只拷 `harbor.db` 就是完整的；但会有短暂停机，不推荐在有人的时段做。
> 现成的 `harbor.db.bak*` 保留不动，不要覆盖。

### 3.2 第 1 步：准备云主机、域名与解析

1. 买轻量应用服务器（2 核 2G / 3 Mbps 量级足够：当前库 < 1 MB，4 秒轮询的请求都很小；主要看流量包与日志占用）。系统选 Ubuntu 22.04/24.04 或 Debian 12。
2. 记录**公网 IP**；云控制台安全组入站放行：`22`（建议只允许自己的 IP）、`80`、`443`；**不要放行 8000/8099**。
3. 域名：注册/实名（大陆服务器必须先完成域名实名再做 ICP 备案，备案通过前 80/443 的域名访问会被服务商拦截）。
4. 添加 DNS A 记录：`harbor.example.com → 云主机公网 IP`（下文的 `harbor.example.com` 请全部替换成你的真实域名）。等待生效：`dig +short harbor.example.com` 或 `nslookup harbor.example.com`。

### 3.3 第 2 步：云主机初始化（目录、用户、文件）

用 root（或 `sudo -i`）执行：

```bash
apt-get update
apt-get install -y python3 sqlite3 ufw curl
python3 --version          # 需要 >= 3.8

# 专用低权限用户 + 目录
id memoryharbor >/dev/null 2>&1 || useradd --system --home-dir /var/lib/memory-harbor --shell /usr/sbin/nologin memoryharbor
install -d -o root -g root -m 755 /opt/memory-harbor /opt/memory-harbor/server
install -d -o memoryharbor -g memoryharbor -m 750 /var/lib/memory-harbor
install -d -o root -g root -m 700 /var/backups/memory-harbor
```

把两样东西传到云主机（本地 Git Bash 执行；没有 scp 就用 WinSCP / 云控制台文件上传）：

```bash
# 1) 服务端代码（v8 的 server/harbor_server.py）
scp /d/memory-harbor/server/harbor_server.py root@<云主机IP>:/tmp/harbor_server.py
# 2) 第 0 步做出的快照
scp /d/memory-harbor/server/harbor-snap-<STAMP>.db root@<云主机IP>:/tmp/harbor.db
```

回到云主机安装文件与权限：

```bash
# 代码：root 只读，服务用户只能执行/读取
install -o root -g root -m 644 /tmp/harbor_server.py /opt/memory-harbor/server/harbor_server.py
python3 /opt/memory-harbor/server/harbor_server.py --self-check   # 只跑二维码自检，不建库、不监听

# 数据：专用用户只读写自己的数据目录（SQLite 需要写 -wal/-shm，所以目录必须可写）
install -o memoryharbor -g memoryharbor -m 600 /tmp/harbor.db /var/lib/memory-harbor/harbor.db
chown -R memoryharbor:memoryharbor /var/lib/memory-harbor
ls -la /var/lib/memory-harbor
```

> 注意：`/var/lib/memory-harbor` 目录权限给 `750`、库文件 `600`；**不要**把库放到 web 可访问目录，也不要给 777。Caddy 只做 `reverse_proxy`，**不要**为 `/opt` 或 `/var/lib/memory-harbor` 配 `file_server` / `root`（不要把目录暴露出去）。

### 3.4 第 3 步：systemd 服务（开机自启 + 挂了自动拉回）

```bash
cat > /etc/systemd/system/memory-harbor.service <<'EOF'
[Unit]
Description=Memory Harbor Sync Server (v8)
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=memoryharbor
Group=memoryharbor
WorkingDirectory=/opt/memory-harbor/server
ExecStart=/usr/bin/python3 /opt/memory-harbor/server/harbor_server.py --host 127.0.0.1 --port 8099 --db /var/lib/memory-harbor/harbor.db
Restart=always
RestartSec=3
TimeoutStopSec=15
# 让停止/重启时走 Ctrl+C 同一条路径：main() 的 finally 会 checkpoint WAL
KillSignal=SIGINT
Environment=PYTHONUNBUFFERED=1
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/memory-harbor
StandardOutput=journal
StandardError=journal
SyslogIdentifier=harbor-server

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now memory-harbor
systemctl status memory-harbor --no-pager
journalctl -u memory-harbor -n 80 --no-pager
```

启动日志里应看到：

- `数据文件：/var/lib/memory-harbor/harbor.db`、`监听地址：127.0.0.1:8099（只本机能连）`；
- 若数据里有历史重复，会打印 `[清理] <代号>：合并重复笔记 N 条...`（幂等，只影响重复项）；
- 由于监听的是 `127.0.0.1`，banner 里那句“只有本机能连、好友连不进来”是**预期**的——公网入口是第 3.5 步的 Caddy，不是 8099。

本机自检（此时还没有 HTTPS，只验证后端通了）：

```bash
curl -fsS http://127.0.0.1:8099/health
curl -fsS http://127.0.0.1:8099/stats.json | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['version'], d['totals'], d['db']['path'])"
ss -lntp | grep 8099        # 应为 127.0.0.1:8099，不能是 0.0.0.0:8099
```

### 3.5 第 4 步：Caddy 反代 + 自动 HTTPS + 防火墙

安装 Caddy（Debian/Ubuntu 官方源）：

```bash
apt-get install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list
chmod o+r /usr/share/keyrings/caddy-stable-archive-keyring.gpg /etc/apt/sources.list.d/caddy-stable.list
apt-get update
apt-get install -y caddy
```

写 Caddyfile（把 `harbor.example.com` 换成你的域名）：

```bash
cat > /etc/caddy/Caddyfile <<'EOF'
harbor.example.com {
    encode zstd gzip

    reverse_proxy 127.0.0.1:8099

    header {
        Strict-Transport-Security "max-age=31536000"
        X-Content-Type-Options "nosniff"
        Referrer-Policy "no-referrer"
        -Server
    }

    log {
        output stdout
        format console
    }
}
EOF

caddy validate --config /etc/caddy/Caddyfile
systemctl reload caddy || systemctl restart caddy
systemctl status caddy --no-pager
journalctl -u caddy -n 60 --no-pager
```

说明：
- Caddy 会自动向 Let's Encrypt 申请/续期证书（需要 DNS 已解析到本机且 80/443 可达），并自动把 http 跳到 https；
- Caddy 默认会把原始 `Host` 传给后端，所以服务端 `/qr` 用 Host 生成的二维码地址会变成 `http://harbor.example.com/j?c=...`，扫码后由 Caddy 308 跳到 https（能用；见第 6 节的可选小改）；
- 访问日志走 stdout → `journald`；服务端自己的请求日志也在 `journald`（`journalctl -u memory-harbor`）。因为服务端在反代后面看到的客户端 IP 都是 `127.0.0.1`，**要追真实来源 IP 要看 Caddy 的访问日志（journalctl -u caddy）**。

防火墙（先确认 SSH 不会被自己关掉再开）：

```bash
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable
ufw status verbose
```

云控制台安全组的入站规则同步检查：只放行 22/80/443，**不放行 8000、8099**。

DNS 生效后验证：

```bash
dig +short harbor.example.com                      # 应返回云主机公网 IP
curl -fsS https://harbor.example.com/health
curl -sI http://harbor.example.com/health | head -5    # 预期 308 跳到 https
curl -sI https://harbor.example.com/health | head -8   # 应有 strict-transport-security，且无 Server: ...
echo | openssl s_client -servername harbor.example.com -connect harbor.example.com:443 2>/dev/null | openssl x509 -noout -issuer -dates
```

> 如果证书签发失败：先看 `journalctl -u caddy -n 100`；常见原因是 DNS 未生效、云安全组没放 80/443、或中国大陆服务器域名未备案被拦截。修好后续期/重试 `systemctl restart caddy`。

### 3.6 第 5 步：客户端切换与验证（不需要重新打包）

**每个成员做同一件事**（电脑版 / 安卓版 / 网页版都一样）：

1. 进游戏「共建港湾 → 服务器地址」填 **`https://harbor.example.com`**（**不要**带 `:8099`；不要写 `http://`）。
2. 点「连上并同步」。客户端先探 `https://harbor.example.com/health`（超时 1.6 秒），通了以后走正常 `join` / `pull`。
3. 港湾代号不变；本地存档不动。看到城名、成员、心事、积分都在，即迁移成功。

> 客户端兼容性已核对：`configure()` 原样接受 `https://...`；安卓 `HttpURLConnection` 支持 https；网页版（`https://memory-harbor.app.workbuddy.host/...`）连 https 接口不再触发混合内容拦截。只有首次探测 1.6 秒偏紧，跨境链路偶发超时就再点一次“连上并同步”。

**验证清单（逐条做）**：

- [ ] 手机用 **4G/5G（不连家里 WiFi）** 打开 `https://harbor.example.com/health`，能看到 `{"ok":true,...,"version":"8"}`，浏览器锁标正常。
- [ ] A 设备写一条心事 → **4 秒内** B 设备看到（前台 4 秒轮询）；B 写一条 → A 看到；成员在线小点正常。
- [ ] `https://harbor.example.com/stats.json` 的 `totals` 与迁移前基线一致（本次基线：cities 4 / members 6 / notes 8 / cells 8；以切换前重新读到的为准）。
- [ ] 抽一条已知心事（原文首句）确认内容没丢；再抽一格确认格子归属正确。
- [ ] 网页版打开原链接 → 填 `https://harbor.example.com` → 能连上、能拉到数据、浏览器 Console 无 CORS / mixed-content 报错（服务端本来就带 `Access-Control-Allow-Origin: *`）。

**安卓通知验证（可选但建议）**：

```bash
# 连上后，手机上应保存了 https 的 watch_url（debug 包可查）
adb shell run-as com.pengchengai.memoryharbor cat shared_prefs/harbor_notify.xml
# 期望看到 <string name="watch_url">https://harbor.example.com</string> 与 watch_city / watch_name

# 直接模拟后台轮询的那次请求，确认服务器答 200 且 JSON 正常
curl -fsS "https://harbor.example.com/updates?city=<代号>&name=<昵称>"

# 看原生轮询日志（连上后过一会 / 过 15 分钟）
adb logcat -s HarborWatch
```

再去手机「设置 → 应用 → 记忆港湾 → 通知」确认通知权限已开；安卓 13+ 没给权限会静默丢通知（老已知限制，与迁移无关）。

- [ ] 扫一次新二维码：`https://harbor.example.com/qr?code=<代号>&size=240`（游戏内展示的码）→ 扫码打开后会从 http 跳到 https 落地页 `/j?c=<代号>`，能看到代号。若微信内置浏览器拦截，用系统浏览器/相机扫。
- [ ] **确认所有人切完** 后，停止旧 Windows 上的 `harbor_server.py`（关窗口 / Ctrl+C）；保留 `server/harbor.db` 与 `harbor-snap-*` 作为回滚点。**不要**让部分人继续连 `http://10.2.74.85:8099`（会双库分叉）。

### 3.7 备份、日志轮转与监控（上线当天就配好）

**在线备份脚本**（不要直接 `cp harbor.db`）：

```bash
cat > /usr/local/bin/harbor-backup.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

DB="/var/lib/memory-harbor/harbor.db"
DIR="/var/backups/memory-harbor"
KEEP_DAYS="${KEEP_DAYS:-14}"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="$DIR/harbor-$STAMP.db"

mkdir -p "$DIR"
chmod 700 "$DIR"

# SQLite 在线备份：自动包含 WAL 中尚未 checkpoint 的内容，服务不用停
sqlite3 "$DB" ".backup '$OUT'"
chmod 600 "$OUT"

# 备份必须通过完整性检查，否则删掉并报错（cron 日志里能看到）
if ! sqlite3 "$OUT" "PRAGMA integrity_check;" | grep -qx "ok"; then
  echo "ERROR: backup integrity_check failed: $OUT" >&2
  rm -f "$OUT"
  exit 1
fi

# 只保留最近 KEEP_DAYS 天
find "$DIR" -type f -name 'harbor-*.db' -mtime +"$KEEP_DAYS" -delete
echo "$(date '+%F %T') backup ok: $OUT ($(stat -c%s "$OUT") bytes)"
EOF
chmod 750 /usr/local/bin/harbor-backup.sh
/usr/local/bin/harbor-backup.sh
ls -lh /var/backups/memory-harbor/
```

**每天 03:17 跑一次（cron）**：

```bash
cat > /etc/cron.d/memory-harbor <<'EOF'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
17 3 * * * root /usr/local/bin/harbor-backup.sh >> /var/log/harbor-backup.log 2>&1
EOF
chmod 644 /etc/cron.d/memory-harbor
# 可手动验证一次：
/usr/local/bin/harbor-backup.sh >> /var/log/harbor-backup.log 2>&1; tail -n 3 /var/log/harbor-backup.log
```

**恢复演练（不碰正式库，只验证备份可用）**：

```bash
LATEST=$(ls -t /var/backups/memory-harbor/harbor-*.db | head -1)
cp "$LATEST" /tmp/harbor-restore-test.db
sqlite3 /tmp/harbor-restore-test.db "PRAGMA integrity_check; select count(*) from notes; select count(*) from cities;"
rm -f /tmp/harbor-restore-test.db
```

**日志轮转**：

`harbor-server` 与 `caddy` 都写 systemd journal，由 journald 自动轮转。4 秒轮询下日志量不小（一个前台常驻设备约 2 万行/天量级），必须给 journald 设上限：

```bash
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/harbor.conf <<'EOF'
[Journal]
SystemMaxUse=300M
MaxRetentionSec=30day
EOF
systemctl restart systemd-journald
```

备份日志 `/var/log/harbor-backup.log` 用 logrotate：

```bash
cat > /etc/logrotate.d/memory-harbor <<'EOF'
/var/log/harbor-backup.log {
    weekly
    rotate 8
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
EOF
logrotate -d /etc/logrotate.d/memory-harbor
```

可选：Caddy 访问日志单独落文件（带 `roll_size` 轮转），把 Caddyfile 的 `log` 段换成：

```caddyfile
log {
    output file /var/log/caddy/harbor-access.log {
        roll_size 10mb
        roll_keep 5
    }
    format console
}
```

并先建目录 `install -d -o caddy -g caddy /var/log/caddy`。不换就用 journald，一样能查（而且 journald 里能看到真实客户端 IP，用于排查滥用）。

**监控（探活）**：

最省事：用云商「云监控/拨测」或第三方定时访问 `https://harbor.example.com/health`，连续失败告警。

兜底（本机 cron；只能发现本机服务异常，发现不了公网链路不通）：

```bash
cat > /usr/local/bin/harbor-probe.sh <<'EOF'
#!/usr/bin/env bash
if ! curl -fsS --max-time 5 https://harbor.example.com/health >/dev/null; then
  echo "$(date '+%F %T') health check FAILED" >> /var/log/harbor-probe.log
fi
EOF
chmod 750 /usr/local/bin/harbor-probe.sh
echo '*/5 * * * * root /usr/local/bin/harbor-probe.sh' > /etc/cron.d/memory-harbor-probe
chmod 644 /etc/cron.d/memory-harbor-probe
```

看状态：`systemctl status memory-harbor caddy --no-pager`、`journalctl -u memory-harbor -n 100 --no-pager`、`df -h`（库很小，主要看日志与系统盘）。

**升级流程（以后换新版 `harbor_server.py`）**：

```bash
# 1) 先备份
/usr/local/bin/harbor-backup.sh
# 2) 上传新 py 到 /tmp/harbor_server.py 后：
install -o root -g root -m 644 /tmp/harbor_server.py /opt/memory-harbor/server/harbor_server.py.new
python3 /opt/memory-harbor/server/harbor_server.py.new --self-check     # 不碰库
# 3) 保留旧文件（回滚用）
cp -p /opt/memory-harbor/server/harbor_server.py /opt/memory-harbor/server/harbor_server.py.bak-$(date +%Y%m%d)
# 4) 原子替换并重启
mv /opt/memory-harbor/server/harbor_server.py.new /opt/memory-harbor/server/harbor_server.py
systemctl restart memory-harbor
# 5) 验证
sleep 1
systemctl is-active memory-harbor
curl -fsS https://harbor.example.com/health
journalctl -u memory-harbor -n 60 --no-pager      # 看启动 banner、版本号与 [清理] 行
curl -fsS https://harbor.example.com/stats.json | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['version'], d['totals'])"
```

> 版本升级若涉及数据库结构变化（例如未来 v9 加账号表），旧 py 可能读不了新库；升级前务必留备份，回滚时按 3.8 的库恢复步骤一起回滚。

### 3.8 回滚方案（分级）

**R1 还没切客户端（云上部署失败，现网未动）**：什么都不用回滚；旧 Windows 服务继续跑，先排查云主机（`journalctl -u memory-harbor`、`journalctl -u caddy`、DNS、安全组）。

**R2 已切换，云上服务异常但数据在**：优先“往前修”（重启服务 / 用本机 `/health` 定位 / 恢复上一版 py 或上一份备份），避免回滚丢数据。

**R3 必须整体退回旧 Windows 局域网**（注意：**云上切换后新写入的数据旧库没有**，需先把云库快照带回）：

1. 云上做最后一份快照：
   ```bash
   /usr/local/bin/harbor-backup.sh
   ls -t /var/backups/memory-harbor/harbor-*.db | head -1
   ```
   下载到 Windows，例如 `D:\memory-harbor\incoming\harbor-rollback.db`。
2. 停掉旧 Windows 服务（关窗口 / Ctrl+C；确认 8099 上没有 python 进程）。
3. 备份旧库，并**清掉旧 WAL/SHM**（留着旧 `-wal` 套在新库上会把数据搞坏）：
   ```bat
   cd /d D:\memory-harbor\server
   ren harbor.db harbor.db.before-rollback
   if exist harbor.db-wal del harbor.db-wal
   if exist harbor.db-shm del harbor.db-shm
   copy /Y D:\memory-harbor\incoming\harbor-rollback.db harbor.db
   ```
   （或在 Git Bash 里 `mv harbor.db harbor.db.before-rollback && rm -f harbor.db-wal harbor.db-shm && cp /d/memory-harbor/incoming/harbor-rollback.db harbor.db`）
4. 重新启动旧服务（`run_server.bat` 或 `py -3 harbor_server.py --port 8099`），确认 `/health` 正常、数据条数与云上快照一致。
5. 通知所有成员把服务器地址改回 `http://10.2.74.85:8099`（**仅同一 WiFi 可用**），并接受“从云上快照到回滚期间的新内容没有”的损失。
6. 提醒：不要在这时又让一部分人连云、一部分人连旧机——两边都会继续产生新数据，再次分叉。

**R4 云上数据被误改/删（未做整体回滚）**：

```bash
systemctl stop memory-harbor
# 选一份 Cloud 备份（会把库恢复到备份时刻；之后的写入丢失）
LATEST_OK=/var/backups/memory-harbor/harbor-YYYYMMDD-HHMMSS.db
install -o memoryharbor -g memoryharbor -m 600 "$LATEST_OK" /var/lib/memory-harbor/harbor.db
rm -f /var/lib/memory-harbor/harbor.db-wal /var/lib/memory-harbor/harbor.db-shm
systemctl start memory-harbor
curl -fsS http://127.0.0.1:8099/health
```

**R5 只回滚代码版本**：

```bash
systemctl stop memory-harbor
cp -p /opt/memory-harbor/server/harbor_server.py.bak-YYYYMMDD /opt/memory-harbor/server/harbor_server.py
systemctl start memory-harbor
journalctl -u memory-harbor -n 40 --no-pager
```

**客户端侧回滚**：服务器地址改回 `http://10.2.74.85:8099`（同 WiFi）或在 B 方案中改回 tunnel 地址；本地存档无需动。

### 3.9 迁移后收尾

- 旧电脑上的 `harbor_server.py` 如果短期留作回滚：让它只在内网监听、**告知所有人不要再用**；确认云上稳定 1–2 周后停掉并保留 `harbor.db*` 备份。
- 旧 `server/harbor.db` 及 `harbor.db.bak*` 保留只读，不要删。
- 若之前接过 Cloudflare Tunnel/Tailscale：迁移完成后停掉隧道/退出 tailnet，避免出现第二个入口。
- 写好一段群公告：新地址 `https://harbor.example.com`、怎么填、没收到通知怎么查、内容存在云上、怎么退出/删城。

---

## 4. 上线检查清单（可勾选）

### 4.1 域名与证书
- [ ] 域名已实名（大陆服务器）/ DNS A 记录指向云主机公网 IP，`dig +short` 正确
- [ ] 大陆服务器已完成 ICP 备案；未备案则确认走香港/海外服务器
- [ ] `https://harbor.example.com/health` 返回 200 JSON，证书由 Let's Encrypt 签发且有效期 > 30 天
- [ ] `http://harbor.example.com/health` 返回 308 跳转到 https（没有明文 API 服务）
- [ ] 证书自动续期正常（Caddy `journalctl -u caddy` 无 ACME 报错）

### 4.2 网络与主机安全
- [ ] 云安全组入站仅 22（限来源 IP）/80/443；**未放行 8000/8099**
- [ ] `ufw status verbose` 仅 OpenSSH/80/443
- [ ] `ss -lntp | grep 8099` 显示 `127.0.0.1:8099`，不是 `0.0.0.0:8099`
- [ ] SSH 建议改密钥登录、关闭密码登录（`/etc/ssh/sshd_config` 修改后先另开窗口验证，避免锁死）
- [ ] 服务以 `memoryharbor` 低权限用户运行（`ps -ef | grep harbor_server` 确认）

### 4.3 服务与自启
- [ ] `systemctl is-enabled memory-harbor` = `enabled`，`systemctl is-active memory-harbor` = `active`
- [ ] `systemctl is-active caddy` = `active`
- [ ] 重启演练：`reboot` 后将服务完全自动拉起（或 `systemctl restart memory-harbor` 后 `/health` 正常）
- [ ] 进程被杀后自动拉回：`pkill -f harbor_server.py`，3 秒左右 `/health` 恢复（验证 `Restart=always`）
- [ ] 启动日志显示 v8，`数据文件` 路径为 `/var/lib/memory-harbor/harbor.db`，无不正常 traceback
- [ ] 数据迁移后条数一致：`cities / members / notes(未删) / cells(未删)` 与切换前 `/stats.json` 基线一致（本次读取基线 4 / 6 / 8 / 8；以切换当时为准）
- [ ] 抽查至少 1 条心事原文、1 个格子归属、1 座城的成员名单
- [ ] 如启动日志出现 `[清理]`，确认只是合并历史重复，条数仍与预期一致

### 4.4 备份与日志
- [ ] `/usr/local/bin/harbor-backup.sh` 手动跑成功，备份文件出现在 `/var/backups/memory-harbor/`，且 `PRAGMA integrity_check = ok`
- [ ] 备份 cron 已装（`cat /etc/cron.d/memory-harbor`），次日确认 `tail /var/log/harbor-backup.log` 有成功记录
- [ ] 恢复演练通过（临时库校验不碰正式库）
- [ ] 备份目录权限 700、备份文件 600；是否需要异地备份已拍板（可选：`scp` 到另一台机器或对象存储）
- [ ] journald 已设 `SystemMaxUse=300M`；`logrotate` 已覆盖 `/var/log/harbor-backup.log`
- [ ] 外部探活（云监控或第三方）已指向 `https://harbor.example.com/health`

### 4.5 客户端与通知
- [ ] 电脑版填 `https://harbor.example.com` 能连上
- [ ] 安卓版（**用 4G/5G，不连家里 WiFi**）能连上
- [ ] 网页版能连上，浏览器无 CORS / mixed-content 报错
- [ ] 两端互写心事，4 秒内互见；成员在线状态、积分、聊天/头像/礼物数据正常
- [ ] 二维码扫出来能打开 `/j?c=<代号>`（经 http→https 跳转）
- [ ] 安卓通知权限已开；`shared_prefs/harbor_notify.xml` 里 `watch_url` 是 `https://harbor.example.com`；`curl /updates?city=&name=` 返回 200
- [ ] 所有成员已切到新地址；旧 Windows 服务已停（或仅内网保留且无人使用）

### 4.6 成本与环境
- [ ] 轻量服务器套餐/带宽/流量包确认（量级估算：服务器 ¥30–100/月，域名 ¥70–100/年，证书 ¥0；**以厂商官网实时价格为准**，促销与续费价差异大）
- [ ] 云账号已设费用告警/预算提醒，避免流量或按量计费意外
- [ ] 域名、云主机、DNS 的账号与到期时间有人记得续费

### 4.7 安全与合规（见第 5 节）
- [ ] 已告知所有成员：云上存什么、谁可能看到、如何退出/删除、不要写身份证号/银行卡/密码等敏感信息
- [ ] 看板暴露风险已做决定：启用 Caddy 屏蔽 `/` 与 `/stats.json`，或明确接受公开风险
- [ ] 共享 Token（后续项）已排期或有明确的接受风险结论

---

## 5. 安全与合规提醒

### 5.1 公网无鉴权暴露的实际后果（务必让用户知道）

- **看板就是索引**：`GET /`、`GET /stats.json` 会列出所有港湾的 `code`、城名、成员名、心事数；有了 `code` 就能 `/pull?since=0` 读全部心事、`/push` 写垃圾、`/harbor` 看概况、按发起人昵称调 `/delete` 删城。**不要以为“域名没人知道”是安全措施。**
- **昵称可伪造**：`/delete` 只比对 `by` 与请求中的 `name`，没有密码；任何人都能冒充发起人。`/join`、`/push`、`/chat` 同理。
- **CORS 为 `*`**：任何网页都能从访客浏览器发起跨域请求；现在没有凭据所以危害有限，将来加 Token 时要同步收紧。
- **无限流 / 4MB 请求体 / 每请求一线程**：公网可被刷；即使不恶意，爬虫扫 `/` 也会增加日志与负载。
- **内容敏感**：心事是个人文字，可能夹带真实姓名、照片、情感内容。上线前请由用户向所有成员做一次**知情告知**，并明确“不写敏感个人信息”。

### 5.2 上线前可做的最小加固（**不需要改代码**，是否启用请用户拍板）

1. **公网屏蔽看板与统计接口**（强烈建议；看板改从 SSH 隧道看）：把下面这段加在 Caddyfile 的 `harbor.example.com { ... }` 内、`reverse_proxy` 之前：
   ```caddyfile
   # 公网不暴露城市索引：/ 与 /stats.json 直接 404
   @admin path / /stats.json
   respond @admin 404
   ```
   重载后验证：`curl -s -o /dev/null -w '%{http_code}\n' https://harbor.example.com/` 应为 `404`，而 `curl -s https://harbor.example.com/health` 仍为 200。
   自己要看板时用 SSH 隧道（不开放 8099）：
   ```bash
   ssh -L 8099:127.0.0.1:8099 root@<云主机IP>
   # 然后本机浏览器打开 http://127.0.0.1:8099/
   ```
   > 注意：这只是**藏起索引**，不是鉴权——知道代号的人仍可读写；不要把它当成完整安全方案。
2. **限制请求来源与频率**：Caddy 核心不带限流；需要限流时可在前面加 Nginx `limit_req`（并配 `client_max_body_size 5m;`），或使用 Caddy 限流插件（第三方模块，安装维护成本高）。服务端自身已有兜底：`MAX_BODY=4MB`、`MAX_TEXT=4000`、`PULL_LIMIT=2000`，但没有请求速率限制。最低限度先靠云商基础 DDoS 防护 + 屏蔽看板。
3. **SSH 加固**：仅密钥登录、禁用 root 密码登录（先确认密钥能登再改）、安全组 22 仅放行自己当前 IP；可选 fail2ban。
4. **系统自动安全更新**：`apt-get install -y unattended-upgrades` 并按需开启。
5. **备份与外泄**：备份文件 `600`、目录 `700`；异地备份如用对象存储，桶务必私有；不要发备份文件到群里。
6. **Android 明文开关**：Manifest 里 `usesCleartextTraffic="true"` 是局域网遗留。迁移完成后可在**下一次打包**时改为 `false`（属于代码改动，不在本次范围）；在此之前请确保公网 80 只做跳转、不承载明文 API。

### 5.3 后续项：共享口令 / Token（需小改服务端 + 客户端，建议尽快排期）

> 现状无法真正防止“知道代号的人乱来”。最小可用方案（与现有架构兼容）：

- **服务端**：加一个可选的共享访问令牌（例如启动参数/env `HARBOR_TOKEN` 或同目录 `token.txt`）；设置后，除 `/health`（监控用）外的所有接口都要求请求头 `X-Harbor-Token: <令牌>`，用 `hmac.compare_digest` 常量时间比较，错则 401 `bad_token`；CORS 的 `Allow-Headers` 加上 `X-Harbor-Token`；日志里不打印令牌。
- **客户端**：在「共建港湾」增加“访问口令”输入框并本机保存；`HarborSync` 每个请求带 `X-Harbor-Token` 头；安卓 `HarborNotify.setWatch` 保存口令、`HarborWatchReceiver` 请求带同头；网页版由用户填一次口令，存在本地。
- **更彻底（二期）**：每用户令牌/登录、发起人权限不可伪造、每城成员白名单、审计日志、按 IP/令牌限流、单座城配额（成员数/心事数/单条长度上限——服务端已有 `MAX_TEXT=4000`、`PULL_LIMIT=2000`、`MAX_BODY=4MB`，可再加每城写入速率限制）。
- **不建议**用 Caddy Basic Auth 挡在反代层：游戏客户端不会自动带 `Authorization` 头，会导致三端全部连不上（除非同时改客户端）。

### 5.4 合规提示（非法律意见，以服务商与当地要求为准）

- **ICP 备案**：服务器/域名在中国大陆提供服务，必须完成 ICP 备案（通常还需域名实名；个人备案一般需数天到数周），备案通过前云商可能阻断 80/443；上线后一般还要求在网站底部展示备案号（看板已对公网屏蔽时建议不要把看板直接公开展示，如需展示另议）。**公安联网备案**：按当地要求通常需在开通后 30 日内完成（以当地公安/云商指引为准）。
- **免备案**：香港/新加坡等境外主机通常无需 ICP 备案，但需注意跨境访问质量、服务商条款与数据存储地。
- **个人信息保护（PIPL 等）**：这是在收集/存储他人的文字与可选图片（可能含情感、健康、身份线索）。至少做到：向成员明确告知收集什么/存哪/谁能看/保留多久；提供“退出港湾 / 删除港湾 / 清数据”路径（现有 `/leave`、`/delete`，发起人可删城；服务端删库需运维在服务器上操作）；不收集无关信息、不写敏感个人信息；**不要把未成年人数据放到公网**；删除请求可执行（例如在云上删掉对应城或恢复备份）。
- **跨境**：若用香港/海外服务器，中国境内成员的个人信息会出境；请按需评估并在告知中说明。
- **内容责任**：公网服务需自行对内容负责，不用于违法用途；保留备份与访问日志以便排查（Caddy 访问日志 + journald）。

### 5.5 运维安全小抄

- 不要在聊天/截图里发含代号的看板截图或 `harbor.db`。
- 不在服务器上开 8000/8099；云账号开启登录保护/多因素（如果云商支持）。
- 定期（建议每月）抽查一次：`systemctl status`、`journalctl -u memory-harbor -n 50`、`ls -lh /var/backups/memory-harbor/`、恢复演练一次。
- 升级只换 `harbor_server.py` 一个文件；改 Caddy 配置先 `caddy validate`。

---

## 6. 后续演进（可选，简短）

1. **实时通道**：用 WebSocket 或 SSE 替代 4 秒 `pull` 轮询（当前 4 秒一层太密、耗电且日志量大；SSE 只加一个端点即可，服务端需处理长连接与反代不缓冲，Caddy 配 `flush_interval -1`；有推送后在线判定也更准）。
2. **多城租户与配额**：按城限成员数/条数/写入速率，按 IP / Token 限流；服务端已有 `MAX_BODY` / `MAX_TEXT` / `PULL_LIMIT` 基础，补速率限制即可。
3. **服务端推送通知**：现在安卓靠 15 分钟 AlarmManager 轮询（Doze/厂商省电会延迟）；将来可接 FCM/WebPush 做真正的离线推送，或至少缩短轮询/改用长连接；注意这需要客户端发版与推送服务配额。
4. **身份体系**：账号 + 令牌（替代“昵称即身份”），发起人权限不可伪造，成员名单可控。
5. **运维自动化**：Caddyfile、systemd unit、备份脚本纳入仓库 + 一键升级脚本；备份加异地（对象存储）与每月恢复演练提醒。
6. **小改收口**：二维码改为 https scheme（`qr_content_for`）；`/stats.json` 的 `listen.url` 不再写死 `http://`；公网模式默认关闭看板/统计接口（配置开关）；安卓 `usesCleartextTraffic` 改 `false`（需发版）。
7. **规模**：若单机 SQLite 到了明显瓶颈（几百人同时在线写），再考虑迁 PostgreSQL/托管服务或读写分离；以当前的 4 城/6 人/8 条心事，完全用不上。

---

## 附录：本方案已核实与需以实际为准的部分

**已从代码/现网核实**：
- `harbor_server.py` 为 v8、纯标准库、默认监听 `0.0.0.0:8000`，现网实例通过 `--port 8099` 运行（`/stats.json` 实读）。
- 服务端无 TLS/无账号/无 Token/无限流；`/` 与 `/stats.json` 公开列出港湾代号与成员名；CORS 为 `*`；`/delete` 只按 `by == name` 校验。
- 数据在 `harbor.db`（WAL）；正常停止时会 `wal_checkpoint(TRUNCATE)`；`db_size()` 统计 db+wal。
- 客户端 `HarborSync.configure()` 接受 `https://`；首次探测 `timeout=1.6s`；安卓 `HttpURLConnection` 与网页版 https 的兼容性；安卓后台轮询 15 分钟/`/updates`，prefs 键 `watch_url` 在 `harbor_notify.xml`。
- 二维码内容硬编码 `http://<Host>/j?c=<代号>`；Caddy 带上 Host 后为 `http://域名/j?...`，靠 http→https 跳转可用。
- 现网只读快照数据：**cities 4 / members 6 / notes 8 / cells 8**；`harbor.db` 76 KB + `-wal` 567 KB（统计 658,776 字节）。
- `smoke_test.py` 会留下「冒烟测试城」数据（正式库不要跑）。

**需以实际厂商/环境为准（量级估算，未联网查实时报价）**：
- 轻量服务器、域名、BaaS、Tailscale/Cloudflare 免费额度与条款、中国大陆 ICP/公安备案的具体时长与材料。
- 所有价格均为人民币量级估算（服务器 ¥30–110/月、域名 ¥70–100/年量级），**不要当报价单用**，以官网实时价格为准。
- 文中 Cloudflare Tunnel / Tailscale / Caddy 的安装命令与配置片段按通用用法编写；第三方工具版本更新可能改命令细节，执行前对照其当期官方文档核对一遍。
