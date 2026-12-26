// CDP 流程脚本：按顺序点击/等待/截图，顺带抓 console 与异常
// 用法: node tools/webflow.mjs <url> <outPrefix> "<action>@@<action>..."
//   click:x,y | wait:秒 | shot:名字 | eval:expr | text:字符串
const url = process.argv[2];
const prefix = process.argv[3] || "shot";
const plan = (process.argv[4] || "").split("@@").filter(Boolean);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function pageTarget() {
  for (let i = 0; i < 40; i++) {
    try {
      const j = await (await fetch("http://127.0.0.1:9222/json/list")).json();
      const p = j.find((t) => t.type === "page");
      if (p) return p;
    } catch (_) {}
    await sleep(250);
  }
  throw new Error("CDP 连不上");
}

const page = await pageTarget();
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0;
const pending = new Map();
const logs = [];
ws.addEventListener("message", (ev) => {
  const m = JSON.parse(ev.data);
  if (m.id && pending.has(m.id)) {
    pending.get(m.id)(m.result ?? m.error);
    pending.delete(m.id);
    return;
  }
  if (m.method === "Runtime.consoleAPICalled")
    logs.push(`[${m.params.type}] ` + (m.params.args || []).map((a) => a.value ?? a.description ?? "").join(" "));
  if (m.method === "Runtime.exceptionThrown")
    logs.push(`[EXCEPTION] ${m.params.exceptionDetails.text} ${m.params.exceptionDetails.exception?.description || ""}`.replace(/\s+/g, " "));
});
const send = (method, params = {}) =>
  new Promise((res) => { const i = ++id; pending.set(i, res); ws.send(JSON.stringify({ id: i, method, params })); });

await new Promise((r) => ws.addEventListener("open", r));
await send("Runtime.enable");
await send("Page.enable");
await send("Emulation.setDeviceMetricsOverride", { width: 720, height: 1080, deviceScaleFactor: 1, mobile: true });
if (url && url !== "-") {
  await send("Page.navigate", { url });
  await sleep(9000);
}

const fs = await import("node:fs");
for (const a of plan) {
  const [kind, val] = a.split(/:(.*)/s);
  if (kind === "click") {
    const [x, y] = val.split(",").map(Number);
    for (const type of ["mousePressed", "mouseReleased"]) {
      await send("Input.dispatchMouseEvent", { type, x, y, button: "left", clickCount: 1, buttons: type === "mousePressed" ? 1 : 0 });
      await sleep(60);
    }
    console.log(`[click] ${x},${y}`);
    await sleep(1200);
  } else if (kind === "wait") {
    await sleep(Number(val) * 1000);
  } else if (kind === "text") {
    await send("Input.insertText", { text: val });
    await sleep(400);
  } else if (kind === "touch") {
    // touch:x,y,dy —— 从 (x,y) 起，向上拖 dy 像素（模拟手指滚动）
    const [x, y, dy] = val.split(",").map(Number);
    const pt = (px, py) => [{ x: px, y: py, id: 1, radiusX: 12, radiusY: 12, force: 1 }];
    await send("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: pt(x, y) });
    await sleep(60);
    const steps = 8;
    for (let i = 1; i <= steps; i++) {
      await send("Input.dispatchTouchEvent", { type: "touchMove", touchPoints: pt(x, y - (dy * i) / steps) });
      await sleep(40);
    }
    await send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
    await sleep(500);
    console.log(`[touch] from ${x},${y} dy=${dy}`);
  } else if (kind === "keys") {
    // Godot web 读的是 canvas 上的 keydown（insertText 进不去），只能逐字敲
    for (const ch of val) {
      await send("Input.dispatchKeyEvent", {
        type: "keyDown", text: ch, key: ch, unmodifiedText: ch,
        windowsVirtualKeyCode: ch.toUpperCase().charCodeAt(0),
      });
      await sleep(30);
      await send("Input.dispatchKeyEvent", {
        type: "keyUp", key: ch,
        windowsVirtualKeyCode: ch.toUpperCase().charCodeAt(0),
      });
      await sleep(30);
    }
    console.log(`[keys] ${val}`);
  } else if (kind === "eval") {
    const r = await send("Runtime.evaluate", { expression: val, returnByValue: true, awaitPromise: true });
    console.log("[eval]", JSON.stringify(r?.result?.value ?? r));
  } else if (kind === "reload") {
    await send("Page.navigate", { url });
    await sleep(9000);
    console.log("[reload] done");
  } else if (kind === "shot") {
    const s = await send("Page.captureScreenshot", { format: "png" });
    const f = `${prefix}_${val}.png`;
    fs.writeFileSync(f, Buffer.from(s.data, "base64"));
    console.log("[shot]", f);
  }
}

console.log("=== console ===");
console.log(logs.slice(-25).join("\n") || "(无)");
ws.close();
process.exit(0);
