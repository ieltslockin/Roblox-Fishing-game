// Chụp giao diện bước 2 (Node + Playwright có sẵn trên máy, KHÔNG cài lại):
//   1. gọi Lune (snapshot.luau) cho từng cỡ màn hình -> JSON cây GUI
//   2. mở render.html trong Chromium, vẽ từng JSON rồi chụp PNG
//   3. ghi danh sách lỗi tự dò (chữ tràn, chữ nhỏ, vượt màn hình, nút nhỏ, tương phản) ra issues.json / issues.md
//
// Chạy từ thư mục gốc repo:
//   node tools/ui-snapshot/shoot.js [--label after] [--only shop] [--vp 1920,1366,phone] [--debug] [--jpg]
// Kết quả: tools/ui-snapshot/out/<label>/<cỡ màn hình>/<cảnh>.png

const { execFileSync } = require("child_process");
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const ROOT = path.resolve(__dirname, "../..");
const args = process.argv.slice(2);
function arg(name, fallback) {
	const i = args.indexOf("--" + name);
	if (i < 0) return fallback;
	const next = args[i + 1];
	return next && !next.startsWith("--") ? next : true;
}

const label = arg("label", "current");
const only = arg("only", null);
const debug = arg("debug", false) === true;
const jpg = arg("jpg", false) === true;
const VIEWPORTS = [
	{ id: "1920x1080", w: 1920, h: 1080, touch: 0 },
	{ id: "1366x768", w: 1366, h: 768, touch: 0 },
	{ id: "phone-844x390", w: 844, h: 390, touch: 1 },
];
const vpFilter = arg("vp", null);
const viewports = vpFilter
	? VIEWPORTS.filter((v) => String(vpFilter).split(",").some((f) => v.id.includes(f)))
	: VIEWPORTS;

const outRoot = path.join(__dirname, "out", label);

function runLune(vp, profile, jsonDir) {
	const cmd = ["run", "tools/ui-snapshot/snapshot", String(vp.w), String(vp.h), String(vp.touch), jsonDir, profile];
	if (only) cmd.push(String(only));
	try {
		const out = execFileSync("lune", cmd, { cwd: ROOT, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
		process.stdout.write("  " + out.trim() + "\n");
	} catch (err) {
		process.stdout.write(String(err.stdout || ""));
		process.stderr.write(String(err.stderr || ""));
		throw new Error("Lune lỗi khi chụp " + vp.id + " " + profile);
	}
}

(async () => {
	const browser = await chromium.launch();
	const page = await browser.newPage({ deviceScaleFactor: 1 });
	await page.goto("file://" + path.join(__dirname, "render.html"));
	await page.evaluate(async () => {
		const sample = "Thị Trấn Câu Cá ộ ữ ẫ Ắ 123";
		const loads = [];
		for (const fam of ["Montserrat", "Fredoka", "Nunito", "Nunito Sans", "Source Sans 3"]) {
			for (const w of [400, 500, 600, 700, 800, 900]) loads.push(document.fonts.load(`${w} 20px "${fam}"`, sample));
		}
		loads.push(document.fonts.load('20px "Luckiest Guy"', sample));
		loads.push(document.fonts.load('20px "Bangers"', sample));
		await Promise.allSettled(loads);
		await document.fonts.ready;
	});
	const allIssues = {};
	for (const vp of viewports) {
		const jsonDir = path.join(outRoot, "json", vp.id);
		fs.rmSync(jsonDir, { recursive: true, force: true });
		console.log(`${vp.id}: dựng giao diện bằng Lune...`);
		runLune(vp, "rich", jsonDir);
		if (!only || String(only).startsWith("new")) runLune(vp, "new", jsonDir);
		const pngDir = path.join(outRoot, vp.id);
		fs.mkdirSync(pngDir, { recursive: true });
		await page.setViewportSize({ width: vp.w, height: vp.h });
		const files = fs.readdirSync(jsonDir).filter((f) => f.endsWith(".json") && f !== "index.json");
		for (const file of files) {
			const data = JSON.parse(fs.readFileSync(path.join(jsonDir, file), "utf8"));
			const issues = await page.evaluate(([d, o]) => window.renderSnapshot(d, o), [data, { debug }]);
			const name = file.replace(/\.json$/, "");
			const target = path.join(pngDir, name + (jpg ? ".jpg" : ".png"));
			await page.locator("#stage").screenshot(jpg ? { path: target, type: "jpeg", quality: 82 } : { path: target });
			allIssues[vp.id + "/" + name] = issues;
		}
		console.log(`  ${files.length} ảnh -> ${path.relative(ROOT, pngDir)}`);
	}
	await browser.close();
	fs.writeFileSync(path.join(outRoot, "issues.json"), JSON.stringify(allIssues, null, 1));
	// Tóm tắt dạng bảng
	const lines = ["# Lỗi tự dò (" + label + ")", ""];
	const counts = {};
	for (const [key, list] of Object.entries(allIssues)) {
		if (!list.length) continue;
		lines.push("## " + key, "");
		for (const it of list) {
			counts[it.kind] = (counts[it.kind] || 0) + 1;
			lines.push("- **" + it.kind + "** `" + it.path.replace(/^FishingGameUI\/Root\//, "") + "` — " + it.detail);
		}
		lines.push("");
	}
	lines.splice(2, 0, "Tổng: " + Object.entries(counts).map(([k, v]) => k + " " + v).join(", "), "");
	fs.writeFileSync(path.join(outRoot, "issues.md"), lines.join("\n"));
	console.log("Lỗi tự dò:", counts, "->", path.relative(ROOT, path.join(outRoot, "issues.md")));
})().catch((err) => {
	console.error(err);
	process.exit(1);
});
