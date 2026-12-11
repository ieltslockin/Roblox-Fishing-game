// Playwright smoke test có chụp ảnh màn hình (Chromium có sẵn: require('playwright')).
//   node web/tests/smoke.js            -> thử web/ (mã nguồn)
//   node web/tests/smoke.js web-dist   -> thử bản build (web-dist/)
// Ảnh lưu ở web/tests/screenshots/ (không đưa vào git).
"use strict";
const path = require("path");
const fs = require("fs");
const http = require("http");
const { chromium } = require("playwright");

const ROOT = path.join(__dirname, "..", "..");
const target = path.resolve(ROOT, process.argv[2] || "web");
const SHOTS = path.join(__dirname, "screenshots", path.basename(target));
fs.mkdirSync(SHOTS, { recursive: true });

const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".css": "text/css", ".json": "application/json", ".txt": "text/plain; charset=utf-8" };
// Header chung trong _headers (Cloudflare Pages) của bản build, để thử luôn Content-Security-Policy
function globalHeaders(dir) {
  const file = path.join(dir, "_headers");
  if (!fs.existsSync(file)) return {};
  const out = {};
  let inAll = false;
  for (const line of fs.readFileSync(file, "utf8").split("\n")) {
    if (!line.startsWith(" ")) { inAll = line.trim() === "/*"; continue; }
    const m = /^\s+([^:]+):\s*(.*)$/.exec(line);
    if (inAll && m) out[m[1]] = m[2];
  }
  return out;
}
function serve(dir) {
  const extra = globalHeaders(dir);
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      let p = decodeURIComponent(req.url.split("?")[0]);
      if (p.endsWith("/")) p += "index.html";
      const file = path.join(dir, p);
      if (!file.startsWith(dir) || !fs.existsSync(file) || fs.statSync(file).isDirectory()) { res.writeHead(404); res.end("404"); return; }
      res.writeHead(200, Object.assign({ "content-type": TYPES[path.extname(file)] || "application/octet-stream" }, extra));
      fs.createReadStream(file).pipe(res);
    });
    server.listen(0, "127.0.0.1", () => resolve(server));
  });
}

let failures = 0;
function ok(cond, msg) {
  console.log((cond ? "✔ " : "✗ ") + msg);
  if (!cond) failures++;
}

(async () => {
  const server = await serve(target);
  const base = `http://localhost:${server.address().port}/`;
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 844, height: 390 }, hasTouch: true, locale: "vi-VN", permissions: ["clipboard-read", "clipboard-write"] });
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  const shot = (name) => page.screenshot({ path: path.join(SHOTS, name + ".png") });
  // Chạy nhanh đồng hồ game kèm "bot" kéo cá / giao tranh bên trong trang
  const advance = (seconds, until) => page.evaluate(([seconds, until]) => {
    const g = TTCC.App.game;
    for (let t = 0; t < seconds; t += 0.05) {
      const s = g.rt.session;
      if (s && s.state === "Reeling" && s.reel) g.reelHold(!s.reel.Thrashing && s.reel.Tension < 0.55 && s.reel.Stamina > s.reel.Params.StaminaMax * 0.25);
      const f = g.rt.fight;
      if (f) {
        if (f.pending && !f.pending.attack.Unavoidable && f.pending.lanes.includes(f.lane)) g.dodge([-1, 0, 1].find((l) => !f.pending.lanes.includes(l)));
        g.useSkill("RodStrike");
      }
      g.update(0.05);
      if (until === "reeling" && s && s.state === "Reeling") return true;
      if (until === "idle" && !g.rt.session && !g.rt.fight && !g.rt.auto) return true;
      if (until === "windup" && f && f.pending) return true;
    }
    return false;
  }, [seconds, until]);

  await page.goto(base + "index.html");
  await page.waitForTimeout(400);
  await shot("01-title");
  ok(await page.isVisible("#title"), "màn hình đầu hiện");
  await page.click("#title .btn.green");
  await page.waitForTimeout(200);
  await shot("02-welcome");
  await page.click("#modal .btn.green");
  ok(await page.evaluate(() => TTCC.App.game.data.Tutorial.Started), "bắt đầu hướng dẫn tân thủ");

  // Câu cá: chạm mặt nước -> mồi nền -> gắn mồi -> quăng
  await page.mouse.click(430, 190);
  await page.waitForTimeout(1200);
  await shot("03-groundbait");
  ok(await page.evaluate(() => !!TTCC.App.game.rt.chum), "chạm mặt nước rải mồi nền tạo bọt nước");
  ok(await advance(60, "reeling"), "cá cắn câu");
  await page.waitForTimeout(700);
  await page.locator("#holdbtn").dispatchEvent("pointerdown");
  await page.waitForTimeout(500);
  await shot("04-reeling");
  await page.locator("#holdbtn").dispatchEvent("pointerup");
  ok(await advance(60, "idle"), "kéo xong ván câu");
  await page.waitForTimeout(300);
  await shot("05-after-catch");

  // Giao tranh (nút dev đánh cá cấp 3)
  await page.evaluate(() => { TTCC.App.game.rt.place = "dock"; TTCC.App.game.dev("fight", 6); });
  await page.waitForTimeout(1200);
  await shot("06-fight-intro");
  ok(await advance(10, "windup"), "cá gồng đòn (báo hiệu làn)");
  await page.waitForTimeout(150);
  await shot("07-fight-windup");
  await page.keyboard.press("Digit1");
  await page.evaluate(() => TTCC.App.game.dev("level") || TTCC.App.game.dev("level"));
  ok(await advance(400, "idle"), "giao tranh kết thúc");
  await page.waitForTimeout(400);
  await shot("08-fight-end");

  // Các bảng
  for (const [place, name] of [["character", "09-character"], ["shop", "10-shop"], ["craft", "11-craft"], ["farm", "12-farm"], ["quest", "13-quest"], ["training", "14-training"]]) {
    await page.click(`.navb[data-place="${place}"]`);
    await page.waitForTimeout(250);
    ok(await page.isVisible("#panel"), "mở bảng " + place);
    await shot(name);
  }
  await page.click(".navb[data-place=farm]");
  await page.click("#panel .bigbtn");
  ok(await page.evaluate(() => TTCC.App.game.count("Waste") > 0), "thu phân ở nhà xí");
  await page.click("#panel .x");
  ok(await page.isHidden("#panel"), "đóng bảng về bến");

  // Song ngữ
  await page.click("#hud .chip.btnish >> nth=1");
  await page.waitForTimeout(200);
  await page.click(".navb[data-place=shop]");
  await page.waitForTimeout(200);
  await shot("15-english-shop");
  ok((await page.textContent("#panel h2")).includes("Old Tu"), "đổi sang tiếng Anh");
  await page.click("#panel .x");

  // Góp ý
  await page.click("#hud .chip.btnish >> nth=2");
  await page.click("text=Feedback");
  await page.fill("#modal textarea", "Smoke test feedback");
  await page.click("text=Copy report");
  await page.waitForTimeout(300);
  await shot("16-feedback");
  const clip = await page.evaluate(() => navigator.clipboard.readText().catch(() => ""));
  ok(clip.includes("Smoke test feedback") && clip.includes("Cấp"), "báo cáo góp ý được sao chép");
  await page.keyboard.press("Escape");

  // Lưu & nạp lại
  const level = await page.evaluate(() => { TTCC.App.save(); return TTCC.App.game.data.Level; });
  await page.reload();
  await page.waitForTimeout(400);
  ok((await page.textContent("#title")).includes(String(level)), "tải lại trang còn tiến trình (cấp " + level + ")");

  // Bảng dev ẩn
  await page.goto(base + "index.html#dev");
  await page.waitForTimeout(300);
  await page.click("#title .btn.green");
  await page.waitForTimeout(300);
  ok(await page.isVisible(".dev"), "bảng dev hiện với #dev");
  await shot("17-dev");

  // Điện thoại dọc -> nhắc xoay ngang
  await page.setViewportSize({ width: 390, height: 844 });
  await page.waitForTimeout(200);
  ok(await page.isVisible("#rotate"), "điện thoại dọc thì nhắc xoay ngang");
  await shot("18-portrait");

  // Khóa tên miền: giả lập một tên miền lạ
  const other = await context.newPage();
  await other.route("https://copycat.example/**", (route) => {
    const p = new URL(route.request().url()).pathname.replace(/^\//, "") || "index.html";
    const file = path.join(target, p);
    if (!fs.existsSync(file)) return route.fulfill({ status: 404, body: "404" });
    route.fulfill({ status: 200, body: fs.readFileSync(file), contentType: TYPES[path.extname(file)] || "application/octet-stream" });
  });
  await other.goto("https://copycat.example/index.html");
  await other.waitForTimeout(400);
  ok(await other.isVisible("#blocked") && !(await other.isVisible("#title")), "tên miền lạ chỉ hiện 'bản chính thức tại …'");
  await other.screenshot({ path: path.join(SHOTS, "19-blocked.png") });

  // file:// cũng chạy được
  const local = await context.newPage();
  const localErrors = [];
  local.on("pageerror", (e) => localErrors.push(e.message));
  await local.goto("file://" + path.join(target, "index.html"));
  await local.waitForTimeout(300);
  ok((await local.isVisible("#title")) && localErrors.length === 0, "mở trực tiếp bằng file:// được");

  ok(errors.length === 0, "không có lỗi JS" + (errors.length ? ": " + errors.join(" | ") : ""));
  await browser.close();
  server.close();
  console.log(failures ? `✗ ${failures} lỗi` : `✔ Smoke test đạt — ảnh ở ${path.relative(ROOT, SHOTS)}`);
  process.exit(failures ? 1 : 0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
