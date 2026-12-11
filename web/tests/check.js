// Kiểm tra bản web không cần trình duyệt:  node web/tests/check.js
//  1) So mọi công thức JS với web/tests/golden.json (kết quả do Formulas.luau / ReelSim.luau tính ra).
//  2) Chơi tự động vài trăm bước bằng phần mô phỏng (sim/*.js): câu, kéo, giao tranh, bán, chế tạo, nhiệm vụ...
//  3) Kiểm tra lưu / nạp / checksum file lưu.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const WEB = path.join(__dirname, "..");
let failures = 0;
let passes = 0;
function ok(cond, msg) {
  if (cond) passes++;
  else {
    failures++;
    console.log("✗ " + msg);
  }
}

// Nạp các file JS theo đúng thứ tự trong index.html (chỉ phần data + sim, không nạp ui/)
function loadGame() {
  const html = fs.readFileSync(path.join(WEB, "index.html"), "utf8");
  const files = [...html.matchAll(/<script src="([^"]+)"/g)].map((m) => m[1]).filter((f) => !f.includes("/ui/"));
  const store = {};
  const ctx = {
    console,
    Math,
    JSON,
    Date,
    localStorage: {
      getItem: (k) => (k in store ? store[k] : null),
      setItem: (k, v) => (store[k] = String(v)),
      removeItem: (k) => delete store[k],
    },
    location: { hostname: "localhost", protocol: "http:" },
  };
  ctx.window = ctx;
  ctx.globalThis = ctx;
  vm.createContext(ctx);
  for (const f of files) vm.runInContext(fs.readFileSync(path.join(WEB, f), "utf8"), ctx, { filename: f });
  return ctx;
}

const ctx = loadGame();
const G = ctx.TTCC;
const F = G.F;
const golden = JSON.parse(fs.readFileSync(path.join(__dirname, "golden.json"), "utf8"));

// ===== 1) Công thức =====
function close(a, b) {
  if (typeof a === "number" && typeof b === "number") {
    if (Number.isInteger(b)) return a === b;
    return Math.abs(a - b) <= 1e-9 * Math.max(1, Math.abs(b));
  }
  if (Array.isArray(b)) return Array.isArray(a) && a.length === b.length && b.every((v, i) => close(a[i], v));
  if (b && typeof b === "object") {
    if (!a || typeof a !== "object") return false;
    return Object.keys(b).every((k) => close(a[k], b[k]));
  }
  return a === b;
}
const constRng = (r) => () => r;
const players = golden.players;
const derivedOf = (pi) => F.derived(players[pi - 1]);
const runners = {
  statBreakdown: (p) => F.statBreakdown(p),
  statTotals: (p) => F.statTotals(p),
  derived: (p) => F.derived(p),
  xpToNext: (l) => F.xpToNext(l),
  xpReward: (a, b) => F.xpReward(a, b),
  fishLevelRange: (t) => F.fishLevelRange(t),
  fishCombatStats: (l, t) => F.fishCombatStats(l, t),
  fishFights: (l) => F.fishFights(l),
  tierWeights: (l, a, b) => F.tierWeights(l, a, b),
  catchTierRange: (a, b) => F.catchTierRange(a, b),
  rollTier: (l, a, b, r) => F.rollTier(l, a, b, constRng(r)),
  fishPrice: (id, w, m) => F.fishPrice(G.Fish[id], w, m),
  gutYield: (id, w) => F.gutYield(G.Fish[id], w),
  craftQualityChances: (l) => F.craftQualityChances(l),
  rollCraftQuality: (l, r) => F.rollCraftQuality(l, constRng(r)),
  reelDifficulty: (a, b) => F.reelDifficulty(a, b),
  biteTime: (s, r) => F.biteTime(s, constRng(r)),
  trainingCost: (l) => F.trainingCost(l),
  dayIndex: (t) => F.dayIndex(t),
  secondsUntilReset: (t) => F.secondsUntilReset(t),
  trainingDailyLimit: (p) => F.trainingDailyLimit(p),
  essenceCost: (n) => F.essenceCost(n),
  skillUpgradeCost: (id, l) => F.skillUpgradeCost(id, l),
  formFor: (id, l) => F.formFor(G.Skills[id], l)[1],
  skillDamage: (id, l, pi, buff) => F.skillDamage(G.Skills[id], l, derivedOf(pi), buff),
  damageTaken: (raw, pi) => F.damageTaken(raw, derivedOf(pi)),
  skillLevelMultiplier: (l) => F.skillLevelMultiplier(l),
  pickAttack: (t, r) => F.pickAttack(t, constRng(r)).Id,
  makeBounty: (l) => F.makeBounty(l),
  formatNumber: (n) => G.util.formatNumber(n),
  formatWeight: (kg, lang) => G.util.formatWeight(kg, lang),
  objectiveApply: (o, c, e, a, b) => {
    const r = F.objectiveApply(o, c, e, a, b);
    return r === null ? false : r;
  },
  makeParams: (t, r, x, s) => G.Reel.makeParams(t, r, x, s),
};
const seen = {};
for (const c of golden.cases) {
  const fn = runners[c.fn];
  if (!fn) {
    ok(false, "golden: chưa có hàm JS cho " + c.fn);
    continue;
  }
  seen[c.fn] = (seen[c.fn] || 0) + 1;
  let out;
  try {
    out = fn(...c.args);
  } catch (e) {
    out = "LỖI " + e.message;
  }
  ok(close(out, c.out), `${c.fn}(${JSON.stringify(c.args).slice(0, 80)}) = ${JSON.stringify(out)} ≠ ${JSON.stringify(c.out)}`);
}
for (const rc of golden.reel.cases) {
  const params = G.Reel.makeParams(rc.tier, rc.rod, rc.resist, rc.stamina);
  const [result, steps] = G.Reel.replay(params, rc.seed, golden.reel.patterns[rc.pattern - 1]);
  ok(result === rc.result && steps === rc.steps, `ReelSim tier ${rc.tier} seed ${rc.seed} mẫu ${rc.pattern}: ${result}/${steps} ≠ ${rc.result}/${rc.steps}`);
}
console.log(`Công thức: ${golden.cases.length} mẫu (${Object.keys(seen).length} hàm) + ${golden.reel.cases.length} ván kéo cá`);

// ===== 2) Chơi tự động (nếu phần game đã có) =====
if (G.newGame) {
  require("./autoplay.js")(G, ok, ctx);
}

console.log(failures === 0 ? `✔ Tất cả đạt (${passes} kiểm tra)` : `✗ ${failures} lỗi / ${passes + failures} kiểm tra`);
process.exit(failures === 0 ? 0 : 1);
