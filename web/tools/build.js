// Đóng gói bản web để đăng lên mạng:  cd web && npm install && node tools/build.js
// Tạo thư mục web-dist/ ở gốc repo (không đưa vào git), gồm:
//   index.html, game.<mã>.js (gộp + nén + làm rối), style.<mã>.css, LICENSE.txt, _headers (Cloudflare Pages).
// KHÔNG có source map, tools/, tests/ hay mã nguồn gốc.
//
// GIỚI HẠN (nói thật): code chạy trên trình duyệt thì người chơi luôn tải được về máy. Nén + làm rối chỉ làm
// việc đọc / sửa / đem đi đăng lại KHÓ và MẤT CÔNG hơn, không chống sao chép tuyệt đối. Xem web/README.md.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");
const crypto = require("crypto");
const { execSync } = require("child_process");

const WEB = path.join(__dirname, "..");
const ROOT = path.join(WEB, "..");
const OUT = path.join(ROOT, "web-dist");
const args = process.argv.slice(2);
const NO_OBFUSCATE = args.includes("--no-obfuscate");

function need(name) {
  try {
    return require(require.resolve(name, { paths: [WEB] }));
  } catch (e) {
    console.error(`Thiếu gói "${name}". Chạy: cd web && npm install`);
    process.exit(1);
  }
}
const terser = need("terser");
const Obfuscator = NO_OBFUSCATE ? null : need("javascript-obfuscator");

(async () => {
  const t0 = Date.now();
  // Thông tin bản quyền
  const brandSrc = fs.readFileSync(path.join(WEB, "game/brand.js"), "utf8");
  const sandbox = { window: {} };
  vm.runInNewContext(brandSrc, sandbox);
  const BRAND = sandbox.window.TTCC_BRAND;
  let commit = "local";
  try { commit = execSync("git rev-parse --short HEAD", { cwd: ROOT }).toString().trim(); } catch (e) {}
  const version = new Date().toISOString().slice(0, 10) + "-" + commit;

  // Danh sách file theo đúng thứ tự trong index.html
  const html = fs.readFileSync(path.join(WEB, "index.html"), "utf8");
  const files = [...html.matchAll(/<script src="([^"]+)"><\/script>/g)].map((m) => m[1]);
  const inline = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
  let bundle = files.map((f) => fs.readFileSync(path.join(WEB, f), "utf8")).join("\n;\n") + "\n;\n" + inline.join("\n;\n");
  bundle = bundle.replace(/Version: "[^"]*"/, `Version: "${version}"`);
  bundle = "(function(){\n" + bundle + "\n})();";

  const notice = `/*! ${BRAND.Title} — © ${BRAND.Year} ${BRAND.Owner}. All rights reserved. Bảo lưu mọi quyền. Không được sao chép, sửa đổi hay đăng lại. Bản chính thức: ${BRAND.OfficialUrl} */`;

  // 1) Nén + đổi tên biến cục bộ
  const min = await terser.minify(bundle, {
    compress: { passes: 2, drop_debugger: true, pure_funcs: [] },
    mangle: { toplevel: true },
    format: { comments: false },
    sourceMap: false,
  });
  let code = min.code;

  // 2) Làm rối ở mức vừa phải (không bật control-flow flattening / dead code để game không chậm)
  if (Obfuscator) {
    code = Obfuscator.obfuscate(code, {
      compact: true,
      target: "browser",
      seed: 20261211,
      identifierNamesGenerator: "hexadecimal",
      renameGlobals: false,
      stringArray: true,
      stringArrayEncoding: ["base64"],
      stringArrayThreshold: 0.75,
      stringArrayRotate: true,
      stringArrayShuffle: true,
      stringArrayIndexShift: true,
      stringArrayWrappersCount: 1,
      splitStrings: false,
      controlFlowFlattening: false,
      deadCodeInjection: false,
      debugProtection: false,
      selfDefending: false,
      transformObjectKeys: false,
      unicodeEscapeSequence: false,
      sourceMap: false,
    }).getObfuscatedCode();
  }
  code = notice + "\n" + code;

  // CSS gọn
  let css = fs.readFileSync(path.join(WEB, "game/style.css"), "utf8")
    .replace(/\/\*[\s\S]*?\*\//g, "")
    .replace(/\s+/g, " ")
    .replace(/\s*([{}:;,>])\s*/g, "$1")
    .replace(/;}/g, "}")
    .trim();
  css = notice + "\n" + css;

  const hash = (s) => crypto.createHash("sha256").update(s).digest("hex").slice(0, 10);
  const jsName = `game.${hash(code)}.js`;
  const cssName = `style.${hash(css)}.css`;

  // index.html: bỏ các script lẻ, thay bằng một file
  let page = html
    .replace(/\s*<!--[\s\S]*?-->/g, "")
    .replace(/\s*<script src="[^"]+"><\/script>/g, "")
    .replace(/\s*<script>[\s\S]*?<\/script>/g, "")
    .replace('href="game/style.css"', `href="${cssName}"`)
    .replace("</body>", `<script src="${jsName}"></script>\n</body>`)
    .replace("<head>", `<head>\n<!-- © ${BRAND.Year} ${BRAND.Owner}. All rights reserved. ${BRAND.OfficialUrl} -->`)
    .replace(/\n\s*\n/g, "\n");

  const license = [
    `${BRAND.Title} — bản web thử nghiệm`,
    `Copyright © ${BRAND.Year} ${BRAND.Owner}. All rights reserved.`,
    `Bản quyền © ${BRAND.Year} ${BRAND.Owner}. Bảo lưu mọi quyền.`,
    "",
    "Toàn bộ mã nguồn, dữ liệu, hình ảnh, chữ và thiết kế trò chơi trong thư mục này thuộc quyền sở hữu của chủ game.",
    "Bạn được phép chơi trò chơi tại địa chỉ chính thức. Không được sao chép, sửa đổi, dịch ngược, phân phối lại,",
    "đăng lại ở nơi khác hay dùng cho mục đích thương mại khi chưa có sự đồng ý bằng văn bản của chủ game.",
    "",
    "All code, data, images, text and game design in this directory are proprietary. You may play the game at the",
    "official address. Copying, modifying, reverse engineering, redistributing, re-hosting or commercial use without",
    "written permission from the owner is prohibited.",
    "",
    `Bản chính thức / Official build: ${BRAND.OfficialUrl}`,
    `Phiên bản / Version: ${version}`,
    "",
  ].join("\n");

  // Cloudflare Pages: header bảo mật. frame-ancestors 'none' = trang khác không nhúng game bằng iframe được.
  const headers = [
    "/*",
    "  X-Content-Type-Options: nosniff",
    "  X-Frame-Options: DENY",
    "  Referrer-Policy: strict-origin-when-cross-origin",
    "  Permissions-Policy: camera=(), microphone=(), geolocation=()",
    "  Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; connect-src 'self'; frame-ancestors 'none'; base-uri 'self'; form-action 'none'",
    "/index.html",
    "  Cache-Control: no-cache",
    "/",
    "  Cache-Control: no-cache",
    "/game.*",
    "  Cache-Control: public, max-age=31536000, immutable",
    "/style.*",
    "  Cache-Control: public, max-age=31536000, immutable",
    "",
  ].join("\n");

  fs.rmSync(OUT, { recursive: true, force: true });
  fs.mkdirSync(OUT, { recursive: true });
  fs.writeFileSync(path.join(OUT, "index.html"), page);
  fs.writeFileSync(path.join(OUT, jsName), code);
  fs.writeFileSync(path.join(OUT, cssName), css);
  fs.writeFileSync(path.join(OUT, "LICENSE.txt"), license);
  fs.writeFileSync(path.join(OUT, "_headers"), headers);
  fs.writeFileSync(path.join(OUT, "robots.txt"), "User-agent: *\nAllow: /\n");

  const kb = (s) => (Buffer.byteLength(s) / 1024).toFixed(0) + " KB";
  console.log(`Đã build web-dist/ (${version}) trong ${((Date.now() - t0) / 1000).toFixed(1)}s`);
  for (const f of fs.readdirSync(OUT)) console.log("  " + f.padEnd(28) + kb(fs.readFileSync(path.join(OUT, f))));
  console.log(NO_OBFUSCATE ? "  (đã tắt làm rối: --no-obfuscate)" : "  JS: gộp + terser + javascript-obfuscator (mức vừa), không có source map");
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
