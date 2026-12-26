// 用 Edge headless + CDP 跑一次 web 冒烟：抓 console/异常/网络失败 + 截图
// 用法: node tools/websmoke.mjs <url> <out.png> [等待秒数] [宽] [高]
const url = process.argv[2] || "http://127.0.0.1:8188/index.html";
const out = process.argv[3] || "smoke.png";
const waitS = Number(process.argv[4] || 25);
const W = Number(process.argv[5] || 720);
const H = Number(process.argv[6] || 1080);

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function targets() {
  for (let i = 0; i < 40; i++) {
    try {
      const r = await fetch("http://127.0.0.1:9222/json/list");
      const j = await r.json();
      const page = j.find((t) => t.type === "page");
      if (page) return page;
    } catch (_) {}
    await sleep(250);
  }
  throw new Error("连不上 CDP，Edge 没起来？");
}

const page = await targets();
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0;
const pending = new Map();
const logs = [];
const fails = [];

const send = (method, params = {}) =>
  new Promise((res) => {
    const myId = ++id;
    pending.set(myId, res);
    ws.send(JSON.stringify({ id: myId, method, params }));
  });

ws.addEventListener("message", (ev) => {
  const m = JSON.parse(ev.data);
  if (m.id && pending.has(m.id)) {
    pending.get(m.id)(m.result ?? m.error);
    pending.delete(m.id);
    return;
  }
  if (m.method === "Runtime.consoleAPICalled") {
    const txt = (m.params.args || [])
      .map((a) => a.value ?? a.description ?? a.type)
      .join(" ");
    logs.push(`[${m.params.type}] ${txt}`);
  }
  if (m.method === "Runtime.exceptionThrown") {
    const d = m.params.exceptionDetails;
    logs.push(`[EXCEPTION] ${d.text} ${d.exception?.description || ""}`.trim());
  }
  if (m.method === "Log.entryAdded") {
    const e = m.params.entry;
    if (e.level === "error" || e.level === "warning")
      logs.push(`[${e.level}] ${e.text} ${e.url || ""}`.trim());
  }
  if (m.method === "Network.loadingFailed") {
    fails.push(`${m.params.errorText} ${m.params.blockedReason || ""}`.trim());
  }
});

await new Promise((r) => ws.addEventListener("open", r));
await send("Runtime.enable");
await send("Log.enable");
await send("Network.enable");
await send("Page.enable");
await send("Emulation.setDeviceMetricsOverride", {
  width: W,
  height: H,
  deviceScaleFactor: 1,
  mobile: true,
});

await send("Page.navigate", { url });
await sleep(waitS * 1000);

// 画面平均亮度：判断是不是黑屏/白屏
const probe = await send("Runtime.evaluate", {
  expression: `(() => {
    const c = document.querySelector('canvas');
    if (!c) return JSON.stringify({canvas:false, title:document.title});
    const gl = c.getContext('webgl2') || c.getContext('webgl');
    return JSON.stringify({
      canvas: true, w: c.width, h: c.height,
      gl: !!gl,
      status: (document.querySelector('#status')||{}).textContent || '',
      bodyText: (document.body.innerText||'').slice(0,120)
    });
  })()`,
  returnByValue: true,
});
const shot = await send("Page.captureScreenshot", { format: "png" });
if (shot?.data) {
  const fs = await import("node:fs");
  fs.writeFileSync(out, Buffer.from(shot.data, "base64"));
}

console.log("=== 页面状态 ===");
console.log(probe?.result?.value ?? JSON.stringify(probe));
console.log("=== console / 异常（最多 40 条）===");
console.log(logs.slice(-40).join("\n") || "(无)");
console.log("=== 网络失败 ===");
console.log([...new Set(fails)].slice(0, 10).join("\n") || "(无)");
console.log("=== 截图 ===", out);
ws.close();
process.exit(0);
