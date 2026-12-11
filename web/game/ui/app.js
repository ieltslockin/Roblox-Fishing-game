// Khởi động bản web: khóa tên miền, màn hình đầu, vòng lặp game, điều khiển (chuột / chạm / phím),
// hiệu ứng theo sự kiện, tự lưu, menu (lưu / xuất / nhập / góp ý), bảng dev ẩn (#dev hoặc chạm 5 lần vào logo).
(function (root) {
  "use strict";
  var G = root.TTCC;
  var I = G.I18n, A = G.Art, F = G.F, C = G.C, S = G.Scene;
  var UI = G.UI, h = UI.h;
  var BRAND = root.TTCC_BRAND || { Title: "Thị Trấn Câu Cá", Owner: "", Year: "", Version: "dev", OfficialUrl: "", OfficialHosts: [] };
  var game = null;
  var speed = 1;
  var errors = [];
  G.App = {};

  root.addEventListener("error", function (e) { errors.push(String(e.message || e) + " @" + (e.lineno || "?")); if (errors.length > 10) errors.shift(); });

  // ===== Khóa tên miền =====
  // Chỉ chạy trên tên miền chính thức (và tên miền con), localhost, 127.0.0.1, file://.
  // Lưu ý: đây chỉ là một lớp làm khó việc đem bản web đi đăng chỗ khác, không chống sao chép tuyệt đối.
  G.App.hostAllowed = function (loc) {
    loc = loc || root.location;
    if (!loc || loc.protocol === "file:") return true;
    var host = String(loc.hostname || "").toLowerCase();
    if (host === "localhost" || host === "127.0.0.1" || host === "[::1]" || host === "") return true;
    return (BRAND.OfficialHosts || []).some(function (o) { return host === o || host.slice(-(o.length + 1)) === "." + o; });
  };
  function showBlocked() {
    var b = UI.$("blocked");
    b.hidden = false;
    UI.clear(b);
    b.appendChild(h("div.logo", "🎣"));
    b.appendChild(h("h1", BRAND.Title));
    b.appendChild(h("p", I.T("Web.OfficialOnly")));
    b.appendChild(h("a.btn", { href: BRAND.OfficialUrl, rel: "noopener" }, BRAND.OfficialUrl.replace(/^https?:\/\//, "")));
    b.appendChild(h("div.foot", I.T("Web.Copyright", BRAND.Year, BRAND.Owner)));
  }

  // ===== Lưu =====
  function save() {
    if (!game) return;
    game.data.Settings.Language = I.lang;
    if (G.Save.write(game.data)) game.dirty = false;
  }
  G.App.save = save;

  // ===== Màn hình đầu =====
  var devTaps = 0;
  function titleScreen() {
    var t = UI.$("title");
    t.hidden = false;
    UI.clear(t);
    var saved = G.Save.read();
    var logo = h("div.logo", "🎣");
    logo.addEventListener("click", function () { if (++devTaps >= 5) { G.App.devEnabled = true; UI.toast("DEV ✓", "Rare"); } });
    t.appendChild(logo);
    t.appendChild(h("h1", I.T("Web.Title")));
    t.appendChild(h("div.muted", I.T("Web.Subtitle")));
    var row = h("div.row", { style: "justify-content:center" });
    if (saved.ok) {
      row.appendChild(h("button.btn.green.big", { onclick: function () { start(saved.data); } }, I.T("Web.Continue") + " · " + I.T("Common.LevelShort", saved.data.Level || 1)));
      row.appendChild(h("button.btn.alt", { onclick: function () { if (root.confirm(I.T("Web.NewGameConfirm"))) start(null); } }, I.T("Web.NewGame")));
    } else {
      if (saved.error === "tampered") UI.toast(I.T("Web.ImportTampered"), "Error");
      row.appendChild(h("button.btn.green.big", { onclick: function () { start(null); } }, I.T("Web.Play")));
    }
    t.appendChild(row);
    t.appendChild(h("div.row", { style: "justify-content:center" }, [
      h("button.btn.alt.small", { onclick: function () { I.set(I.lang === "vi" ? "en" : "vi"); remember(); titleScreen(); } }, I.T("Web.Language")),
      h("button.btn.alt.small", { onclick: importSave }, I.T("Web.Import")),
    ]));
    t.appendChild(h("p.muted", { style: "max-width:560px" }, I.T("Web.TestNote")));
    t.appendChild(h("div.foot", I.T("Web.Copyright", BRAND.Year, BRAND.Owner) + " · " + I.T("Web.Version", BRAND.Version)));
  }
  function remember() { try { localStorage.setItem("ttcc_lang", I.lang); } catch (e) {} }

  function start(data) {
    if (data === null) G.Save.clear();
    game = G.newGame(data);
    if (!game.data.Settings.Language) game.data.Settings.Language = I.lang;
    game.data.Settings.LanguageChosen = true;
    I.set(game.data.Settings.Language);
    UI.$("title").hidden = true;
    S.setGame(game);
    UI.hudInit(game);
    UI.panelsInit(game);
    game.on(onEvent);
    G.App.game = game;
    save();
    var t = game.data.Tutorial;
    if (!t.Done && !t.Started) welcome();
    if (location.hash === "#dev") G.App.devEnabled = true;
    renderDev();
  }

  function welcome() {
    UI.modal([
      h("div", { style: "text-align:center;font-size:3em" }, "🎣🐟"),
      h("h3", { style: "text-align:center" }, I.T("Web.WelcomeTitle")),
      h("p", { style: "text-align:center" }, I.T("Web.WelcomeText")),
      h("div.row", { style: "justify-content:center" }, [
        h("button.btn.green.big", { onclick: function () { game.tutorialStart(); UI.closeModal(); } }, I.T("Web.Start")),
        h("button.btn.alt.small", { onclick: function () { game.tutorialSkip(); UI.closeModal(); } }, I.T("Web.Skip")),
      ]),
    ], { sticky: true });
  }

  // ===== Sự kiện -> hiệu ứng =====
  function onEvent(type, p) {
    if (type === "changed") { UI.refresh(); return; }
    if (type === "notify") { UI.toast(I.T.apply(null, [p.key].concat(p.args)), p.kind); return; }
    var rt = game.rt;
    switch (type) {
      case "chum": if (p.chum) S.splash(p.chum.x, p.chum.y, "#e6fbff", 22); break;
      case "cast": S.splash(p.session.x, p.session.y, "#ffffff", 10); if (!p.inBubbles) UI.toast(I.T("Fishing.CastedNoBubbles"), "Info"); break;
      case "bite":
        S.flash(I.T("Fishing.BiteFlash"), G.rarity(p.tier).Color, 1.0);
        S.splash(p.session.x, p.session.y, "#ffffff", 20);
        if (p.fights) UI.toast(I.T("Fishing.BiteFights") + (p.hookTooWeak ? I.T("Fishing.HookTooWeak") : ""), "Error");
        vibrate(60);
        break;
      case "fishingEnded":
        if (p.reason === "Caught" && p.fish) {
          var sp = G.Fish[p.fish.Species];
          S.floatAtWater(I.N(sp) + " · " + I.weight(p.fish.Weight), p.session.x, p.session.y, G.rarity(p.fish.Tier).Color, 26);
          UI.toast(I.T("Fishing.ToastCaught", I.N(sp)) + " (" + I.weight(p.fish.Weight) + ")", p.fish.Tier >= 3 ? "Rare" : "Success");
        } else if (p.reason === "Snapped") { S.flash(I.T("Fishing.FlashSnapped"), "#ff5a5a"); S.shake(10); }
        else if (p.reason === "Exhausted") S.flash(I.T("Fishing.FlashExhausted"), "#ffb35a");
        else if (p.reason === "Escaped") UI.toast(I.T("Fishing.ToastEscaped"), "Info");
        else if (p.reason === "Cancelled") UI.toast(I.T("Fishing.ToastCancelled"), "Info");
        else if (p.reason === "Fight") S.flash(I.T("Combat.FightFlash"), "#ff5a5a", 1.2);
        break;
      case "fishCaught": if (p.isNew) S.floatAtPlayer("✨ " + I.T("Web.NewSpecies"), "#ffd34d", 24); break;
      case "fightStart":
        var f = p.fight;
        if (f.intro > 0) S.cutscene(I.T("World.CutsceneFishAppears", I.N(G.rarity(f.fish.Tier)).toUpperCase()), I.N(f.species) + " · " + I.T("World.CutsceneLevelRarity", f.fish.Level, I.N(G.rarity(f.fish.Tier))), f.intro, G.rarity(f.fish.Tier).Color, "🐉");
        if (!G.App.fightHintShown) { G.App.fightHintShown = true; UI.toast(I.T("Combat.FightHint"), "Info"); }
        break;
      case "windup": vibrate(30); break;
      case "impact":
        if (rt.fight) rt.fight.beam = { lanes: p.lanes, until: game.now + 0.35, color: p.attack.Color };
        if (p.hit) {
          rt.hurtUntil = game.now + 0.3;
          S.floatAtPlayer("-" + p.damage, "#ff5a5a", 30);
          S.shake(p.unavoidable ? 12 : 7);
          vibrate(80);
        } else S.floatAtPlayer(I.T("Combat.Dodged"), "#8ef0b0", 22);
        break;
      case "attackCancelled": S.floatAtWater(I.T("Combat.AttackCancelled"), 0, 13, "#cfe8ff", 20); break;
      case "skill":
        var sk = p.skill;
        var formName = p.formData ? I.N(p.formData) : I.N(sk);
        if (p.cutscene > 0) S.cutscene(formName.toUpperCase(), I.T("World.CutsceneMove", ["I", "II", "III"][p.form - 1] || p.form), p.cutscene, "#ffd34d", UI.SKILL_ICON[sk.Id]);
        else S.floatAtPlayer(UI.SKILL_ICON[sk.Id] + " " + formName, "#fff", 20);
        break;
      case "skillHit":
        if (p.damage) {
          S.floatAtWater((p.crit ? "💥 " : "") + I.num(p.damage), 0, 13, p.crit ? "#ffd34d" : "#ffffff", p.crit ? 40 : 30);
          S.splash(0, 13, "#ffffff", 12);
          if (rt.fight) rt.fight.hurtUntil = game.now + 0.25;
        }
        if (p.heal) S.floatAtPlayer("+" + p.heal + " ❤", "#3ddc84", 28);
        if (p.buff) S.floatAtPlayer(I.T("Combat.Buff", p.buff), "#ff7a3a", 22);
        if (p.stun) S.floatAtWater(I.T("Combat.Stun", p.stun), 0, 16, "#ffe49a", 22);
        break;
      case "noMana": UI.toast(I.T("Combat.NoManaHint", p.cost), "Error"); break;
      case "potion": S.floatAtPlayer("🧪", "#3ddc84", 34); break;
      case "fightEnd":
        S.clearCutscene();
        if (p.result === "Victory") { S.flash(I.T("Web.Victory"), "#ffd34d", 1.6); UI.toast(I.T("Combat.VictoryToast", I.N(p.species), I.num(p.xp)), "LevelUp"); }
        else if (p.result === "Defeat") { S.flash(I.T("Web.Defeat"), "#ff5a5a", 1.6); UI.toast(I.T("Combat.DefeatToast", I.N(p.species)), "Error"); }
        else if (p.result === "Fled") UI.toast(I.T("Combat.FledToast", I.N(p.species)), "Info");
        else UI.toast(I.T("Combat.EscapedToast", I.N(p.species)), "Info");
        break;
      case "levelUp": S.flash(I.T("Hud.LevelUp") + " " + p.level, "#ffd34d", 1.8); vibrate([40, 40, 80]); break;
      case "need": UI.modal([h("h3", I.T(p.what === "Bait" ? "Server.NeedBait" : "Server.NeedGroundBait")), UI.howToGet(p.what), h("div.row", h("button.btn.alt", { onclick: UI.closeModal }, I.T("Common.Close")))]); break;
      case "tutorial":
        if (p.done && !p.skipped) S.flash("🎉", "#ffd34d", 1.5);
        var step = game.tutorialStep();
        if (step && step.Action === "OpenCharacter") UI.open("character", "stats");
        break;
      case "skillUpgraded": if (p.newForm) S.flash(I.T("Web.Form", p.newForm) + "!", "#ffd34d", 1.5); break;
      case "questTurnedIn": S.flash("🎁", "#b57bff", 1.2); break;
    }
  }
  function vibrate(p) { try { if (navigator.vibrate) navigator.vibrate(p); } catch (e) {} }

  // ===== Điều khiển =====
  function bindInput() {
    var canvas = UI.$("scene");
    var reelPointer = null;
    canvas.addEventListener("pointerdown", function (e) {
      if (!game || UI.current() !== "dock" || UI.modalOpen()) return;
      var r = canvas.getBoundingClientRect();
      var px = e.clientX - r.left, py = e.clientY - r.top;
      var s = game.rt.session;
      if (s && s.state === "Reeling") { reelPointer = e.pointerId; game.reelHold(true); return; }
      if (game.rt.fight) {
        // chạm nửa trái / phải màn hình để né
        game.dodgeBy(px < r.width / 2 ? -1 : 1);
        return;
      }
      if (!S.isWater(px, py)) return;
      var w = S.toWater(px, py);
      if (!w) return;
      game.tapWater(w.x, w.y, UI.prefs.groundBait, UI.prefs.bait);
    });
    var up = function (e) { if (reelPointer !== null && e.pointerId === reelPointer) { reelPointer = null; game && game.reelHold(false); } };
    canvas.addEventListener("pointerup", up);
    canvas.addEventListener("pointercancel", up);
    canvas.addEventListener("contextmenu", function (e) { e.preventDefault(); });

    var held = {};
    root.addEventListener("keydown", function (e) {
      if (!game || e.target.tagName === "TEXTAREA" || e.target.tagName === "INPUT") return;
      if (held[e.code]) return;
      held[e.code] = true;
      var k = e.code;
      var s = game.rt.session;
      if (k === "Space" || k === "KeyE") {
        e.preventDefault();
        if (s && s.state === "Reeling") game.reelHold(true);
        else if (k === "KeyE" && UI.current() === "dock" && !game.rt.fight) {
          if (s) game.cancelFishing();
          else game.tapWater(0, C.Fishing.CastDistance, UI.prefs.groundBait, UI.prefs.bait);
        }
      }
      if (game.rt.fight) {
        if (k === "KeyA" || k === "ArrowLeft") game.dodgeBy(-1);
        if (k === "KeyD" || k === "ArrowRight") game.dodgeBy(1);
        var m = /^Digit([1-6])$/.exec(k);
        if (m) game.useSkill(G.D.Skills.List[Number(m[1]) - 1].Id);
      }
      if (k === "KeyH") game.usePotion();
      if (k === "KeyG" && !game.rt.fight) game.throwGroundBait((game.pickOwned("GroundBait", UI.prefs.groundBait, game.zone()) || {}).Id);
      if (k === "KeyR" && !game.rt.fight) { var b = game.pickOwned("Bait", UI.prefs.bait); if (b) game.attachBait(b.Id); else game.needBait(); }
      if (k === "KeyC") UI.open("character");
      if (k === "KeyB") UI.open("character", "bag");
      if (k === "Escape") { if (UI.modalOpen()) UI.closeModal(); else if (UI.current() !== "dock") UI.open("dock"); }
    });
    root.addEventListener("keyup", function (e) {
      held[e.code] = false;
      if (game && (e.code === "Space" || e.code === "KeyE")) game.reelHold(false);
    });
    root.addEventListener("blur", function () { if (game) game.reelHold(false); });
    root.addEventListener("resize", S.resize);
    document.addEventListener("visibilitychange", function () { if (document.hidden) save(); });
    root.addEventListener("pagehide", save);
  }

  // ===== Menu / góp ý / file lưu =====
  UI.toggleLanguage = function () {
    I.set(I.lang === "vi" ? "en" : "vi");
    remember();
    if (game) { game.data.Settings.Language = I.lang; UI.hudInit(game); UI.renderPanel(); renderDev(); }
    UI.toast(I.T("Common.LanguageSwitched"), "Info");
  };
  UI.openMenu = function () {
    UI.modal([
      h("h3", "☰ " + I.T("Web.Menu")),
      h("div.grid", [
        h("button.btn", { onclick: function () { save(); UI.toast(I.T("Web.Saved"), "Success"); UI.closeModal(); } }, I.T("Web.Save")),
        h("button.btn.alt", { onclick: exportSave }, I.T("Web.Export")),
        h("button.btn.alt", { onclick: importSave }, I.T("Web.Import")),
        h("button.btn.blue", { onclick: feedback }, I.T("Web.Feedback")),
        h("button.btn.alt", { onclick: UI.toggleLanguage }, I.T("Web.Language")),
        h("button.btn.red", { onclick: function () { if (root.confirm(I.T("Web.NewGameConfirm"))) { G.Save.clear(); UI.closeModal(); start(null); } } }, I.T("Web.Reset")),
      ]),
      h("p.muted", { style: "font-size:.8em" }, [I.T("Web.TestNote"), h("br"), I.T("Web.Copyright", BRAND.Year, BRAND.Owner) + " · " + I.T("Web.Version", BRAND.Version)]),
      h("div.row", h("button.btn.alt", { onclick: UI.closeModal }, I.T("Common.Close"))),
    ]);
  };
  function exportSave() {
    save();
    var text = G.Save.exportText(game.data);
    var blob = new Blob([text], { type: "application/json" });
    var a = h("a", { href: URL.createObjectURL(blob), download: "thi-tran-cau-ca-save-" + new Date().toISOString().slice(0, 10) + ".json" });
    document.body.appendChild(a);
    a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
  }
  function importSave() {
    var input = h("input", { type: "file", accept: ".json,application/json" });
    input.addEventListener("change", function () {
      var file = input.files && input.files[0];
      if (!file) return;
      var reader = new FileReader();
      reader.onload = function () {
        var res = G.Save.unpack(String(reader.result));
        if (!res.ok) { UI.toast(I.T(res.error === "tampered" ? "Web.ImportTampered" : "Web.ImportBad"), "Error"); return; }
        UI.closeModal();
        start(res.data);
        UI.toast(I.T("Web.Imported"), "Success");
      };
      reader.readAsText(file);
    });
    input.click();
  }
  function report(comment) {
    var d = game ? game.data : null;
    var lines = [
      "[Thị Trấn Câu Cá — góp ý bản web]",
      "Phiên bản: " + BRAND.Version + " · " + new Date().toISOString(),
      "Trang: " + location.host + location.pathname,
      "Máy: " + navigator.userAgent,
      "Màn hình: " + root.innerWidth + "x" + root.innerHeight + " @" + (root.devicePixelRatio || 1) + " · ngôn ngữ " + I.lang,
    ];
    if (d) {
      var step = game.tutorialStep();
      lines.push("Cấp " + d.Level + " · KN " + d.XP + " · xu " + d.Coins + " · ngọc " + d.Pearls + " · cá đã bắt " + d.Records.TotalCaught + " · đã hạ " + d.Records.TotalDefeated);
      lines.push("Hướng dẫn: " + (d.Tutorial.Done ? (d.Tutorial.Skipped ? "bỏ qua" : "xong") : "bước " + d.Tutorial.Step + (step ? " " + step.Id : "")) + " · nhiệm vụ: " + (d.Quests.Active ? d.Quests.Active.Id + " " + d.Quests.Active.Progress : "chưa nhận") + " · chuỗi " + d.Quests.ChainIndex);
      lines.push("Trang bị: " + JSON.stringify(d.Equipped) + " · vùng " + game.rt.zoneId + " · thời gian chơi phiên này " + Math.round(game.now) + "s");
    }
    if (errors.length) lines.push("Lỗi JS: " + errors.join(" | "));
    lines.push("Thông báo gần đây:");
    UI.recentToasts.slice(-12).forEach(function (t) { lines.push("  " + t); });
    lines.push("Góp ý:");
    lines.push(comment || "(trống)");
    return lines.join("\n");
  }
  function feedback() {
    var ta = h("textarea", { placeholder: I.T("Web.FeedbackPlaceholder") });
    var out = h("textarea", { readonly: true, style: "display:none;min-height:140px;font-size:12px" });
    UI.modal([
      h("h3", I.T("Web.Feedback")),
      h("p.muted", I.T("Web.FeedbackHint")),
      ta,
      out,
      h("div.row", [
        h("button.btn.blue", { onclick: function () {
          var text = report(ta.value.trim());
          out.value = text;
          var done = function () { UI.toast(I.T("Web.Copied"), "Success"); };
          var manual = function () { out.style.display = "block"; out.focus(); out.select(); UI.toast(I.T("Web.CopyManual"), "Info"); };
          if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(done, manual);
          else {
            out.style.display = "block";
            out.select();
            try { if (document.execCommand("copy")) done(); else manual(); } catch (e) { manual(); }
          }
        } }, I.T("Web.Copy")),
        h("button.btn.alt", { onclick: UI.closeModal }, I.T("Common.Close")),
      ]),
    ]);
    setTimeout(function () { ta.focus(); }, 50);
  }
  G.App.report = report;

  // ===== Bảng dev =====
  function renderDev() {
    var old = document.querySelector(".dev");
    if (old) old.remove();
    if (!G.App.devEnabled || !game) return;
    var b = function (label, fn) { return h("button.btn.small.red", { onclick: function () { fn(); UI.refresh(true); } }, label); };
    UI.$("app").appendChild(h("div.dev", [
      h("span", { style: "font-size:11px;align-self:center" }, "DEV"),
      b(I.T("Web.DevCoins"), function () { game.dev("coins"); }),
      b(I.T("Web.DevPearls"), function () { game.dev("pearls"); }),
      b(I.T("Web.DevLevel"), function () { game.dev("level"); }),
      b(I.T("Web.DevItems"), function () { game.dev("items"); }),
      b(I.T("Web.DevPremium"), function () { game.dev("premium"); }),
      b(I.T("Web.DevTrain"), function () { game.dev("train"); UI.open("training"); }),
      b(I.T("Web.DevResetDay"), function () { game.dev("resetDay"); }),
      b(I.T("Web.DevFight", 3), function () { UI.open("dock"); game.dev("fight", 3); }),
      b(I.T("Web.DevFight", 6), function () { UI.open("dock"); game.dev("fight", 6); }),
      b(I.T("Web.DevHeal"), function () { game.dev("heal"); }),
      b(I.T("Web.DevSpeed", speed === 1 ? 5 : 1), function () { speed = speed === 1 ? 5 : 1; renderDev(); }),
      b("✕", function () { G.App.devEnabled = false; renderDev(); }),
    ]));
  }
  G.App.toggleDev = function () { G.App.devEnabled = !G.App.devEnabled; renderDev(); };

  // ===== Vòng lặp =====
  var last = 0, saveClock = 0;
  function frame(time) {
    var dt = last ? Math.min(0.1, (time - last) / 1000) : 0;
    last = time;
    if (game) {
      game.update(dt * speed);
      S.render(time);
      UI.hudFrame();
      UI.tickPanel();
      saveClock += dt;
      if (saveClock > 10) { saveClock = 0; if (game.dirty) save(); }
    }
    root.requestAnimationFrame(frame);
  }

  G.App.boot = function () {
    var lang = null;
    try { lang = localStorage.getItem("ttcc_lang"); } catch (e) {}
    I.set(lang || I.guess());
    document.documentElement.lang = I.lang;
    UI.$("rotate").appendChild(h("div", [h("div.logo", "📱↻"), h("p.big", I.T("Web.Rotate"))]));
    if (!G.App.hostAllowed()) { showBlocked(); return; }
    UI.loadPrefs();
    S.init(UI.$("scene"), null);
    bindInput();
    if (location.hash === "#dev") G.App.devEnabled = true;
    root.addEventListener("hashchange", function () { if (location.hash === "#dev") { G.App.devEnabled = true; renderDev(); } });
    titleScreen();
    root.requestAnimationFrame(frame);
  };
})(typeof window !== "undefined" ? window : globalThis);
