// HUD: thanh trên (cấp, máu, xu, ngọc), thanh điều hướng, thẻ hướng dẫn / nhiệm vụ, thanh câu cá,
// lớp kéo cá và lớp giao tranh. Cập nhật mỗi khung hình nhưng chỉ dựng lại DOM khi nội dung đổi.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var I = G.I18n, A = G.Art, F = G.F, C = G.C;
  var UI = G.UI, h = UI.h;
  var game;
  var el = {};
  var sig = {};

  var PLACES = [
    { id: "dock", icon: "🎣", key: "Web.PlaceDock" },
    { id: "character", icon: "👤", key: "Web.PlaceCharacter" },
    { id: "shop", icon: "🏪", key: "Web.PlaceShop" },
    { id: "craft", icon: "🔨", key: "Web.PlaceCraft" },
    { id: "farm", icon: "🌾", key: "Web.PlaceFarm" },
    { id: "quest", icon: "📜", key: "Web.PlaceQuest" },
    { id: "training", icon: "🏋", key: "Web.PlaceTraining" },
  ];
  UI.PLACES = PLACES;
  var SKILL_ICON = { RodStrike: "🎣", Harpoon: "🔱", ShockNet: "⚡", SecondWind: "💚", SeaFury: "🔥", Whirlpool: "🌀" };
  UI.SKILL_ICON = SKILL_ICON;
  var TUT_ICON = { Fish: "🎣", Sword: "⚔️", Coin: "🪙", Waste: "💩", Wheat: "🌾", GroundBait: "🥣", Character: "👤", Quest: "📜" };
  // Điểm đến của nút 📍 (TutorialData.Waypoint) -> chỗ trong bản web
  UI.WAYPOINT = { Fishing: "dock", Shop: "shop", Outhouse: "farm", Wheat: "farm", Craft: "craft", Quest: "quest", Training: "training" };

  UI.hudInit = function (g) {
    game = g;
    sig = {};
    var hud = UI.clear(UI.$("hud"));
    el.lv = h("div.lv", "1");
    el.hp = UI.bar("hp", 1, 1, "");
    el.xp = UI.bar("xp", 0, 1, "");
    el.pts = h("span.pts", "");
    el.coins = h("span", "0");
    el.pearls = h("span", "0");
    hud.appendChild(h("div.hud-me", { onclick: function () { UI.open("character"); } }, [el.lv, h("div.bars", [el.hp, el.xp]), el.pts]));
    hud.appendChild(h("div.money", [
      h("div.chip", ["🪙", el.coins]),
      h("div.chip.btnish", { onclick: function () { UI.toast(I.T("Web.PearlsOnlyRobux"), "Info"); } }, ["💎", el.pearls]),
      h("button.chip.btnish", { onclick: UI.toggleLanguage, "aria-label": "language" }, I.lang === "vi" ? "🌐 VI" : "🌐 EN"),
      h("button.chip.btnish", { onclick: UI.openMenu, "aria-label": "menu" }, "☰"),
    ]));
    var nav = UI.clear(UI.$("nav"));
    el.nav = {};
    PLACES.forEach(function (p) {
      var b = h("button.navb", { onclick: function () { UI.open(p.id); }, "data-place": p.id }, [p.icon, h("small", I.T(p.key))]);
      el.nav[p.id] = b;
      nav.appendChild(b);
    });
    UI.fishbarInit();
    UI.reelInit();
    UI.combatInit();
  };

  function setText(node, text) { if (node.textContent !== String(text)) node.textContent = text; }

  UI.hudFrame = function () {
    var d = game.data, der = game.derived();
    setText(el.lv, I.T("Common.LevelShort", d.Level));
    UI.setBar(el.hp, game.rt.hp, der.MaxHP, Math.ceil(game.rt.hp) + " / " + der.MaxHP);
    var need = F.xpToNext(d.Level);
    UI.setBar(el.xp, d.Level >= C.MaxLevel ? 1 : d.XP, d.Level >= C.MaxLevel ? 1 : need, d.Level >= C.MaxLevel ? I.T("Common.Max") : I.num(d.XP) + " / " + I.num(need));
    setText(el.pts, d.StatPoints > 0 ? "+" + d.StatPoints : "");
    el.pts.hidden = d.StatPoints <= 0;
    setText(el.coins, I.num(d.Coins));
    setText(el.pearls, I.num(d.Pearls));
    var open = UI.current();
    var step = game.tutorialStep();
    var target = step && d.Tutorial.Started ? (step.Action === "OpenCharacter" ? "character" : UI.WAYPOINT[step.Waypoint]) : null;
    if (!target && d.Tutorial.Done && (game.questComplete() || !d.Quests.Active)) target = "quest";
    PLACES.forEach(function (p) {
      var b = el.nav[p.id];
      b.classList.toggle("on", open === p.id);
      b.classList.toggle("glow", target === p.id && open !== p.id);
    });
    UI.tutorialFrame(step);
    UI.fishbarFrame();
    UI.reelFrame();
    UI.combatFrame();
  };

  // ===== Thẻ hướng dẫn / nhiệm vụ =====
  UI.tutorialFrame = function (step) {
    var box = UI.$("tutorial");
    var d = game.data;
    var hideForAction = game.rt.fight || (game.rt.session && game.rt.session.state === "Reeling") || UI.current() !== "dock";
    var key;
    if (hideForAction) key = "hidden";
    else if (step && d.Tutorial.Started) key = "t:" + step.Id + ":" + d.Tutorial.Progress + I.lang;
    else if (d.Tutorial.Done) {
      var def = game.questActiveDef();
      key = def ? "q:" + def.Id + ":" + d.Quests.Active.Progress + ":" + game.questComplete() + I.lang : "q:none" + I.lang;
    } else key = "hidden";
    if (sig.tut === key) return;
    sig.tut = key;
    UI.clear(box);
    if (key === "hidden") return;
    if (step && d.Tutorial.Started) {
      var target = F.targetOf(step.Objective);
      var dest = step.Action === "OpenCharacter" ? "character" : UI.WAYPOINT[step.Waypoint];
      box.appendChild(h("div.tcard", [
        h("div.ico", TUT_ICON[step.Icon] || "⭐"),
        h("div.grow", [
          h("div.t", step.Index + "/" + G.D.Tutorial.length + " · " + I.field(step, "Title") + (target > 1 ? " (" + d.Tutorial.Progress + "/" + target + ")" : "")),
          h("div.h", I.field(step, "Hint")),
        ]),
        dest && dest !== "dock" ? h("button.btn.small", { onclick: function () { UI.go(dest, step.Waypoint); } }, I.T("Web.Go")) : null,
      ]));
      return;
    }
    var def2 = game.questActiveDef();
    if (def2) {
      var done = game.questComplete();
      box.appendChild(h("div.tcard.quest" + (done ? ".done" : ""), { onclick: function () { UI.open("quest"); } }, [
        h("div.ico", done ? "✅" : "📜"),
        h("div.grow", [
          h("div.t", I.field(def2, "Title")),
          h("div.h", done ? I.T("Hud.QuestDone") : I.T("Quest.Progress", I.num(d.Quests.Active.Progress), I.num(F.targetOf(def2.Objective)))),
        ]),
      ]));
    } else {
      box.appendChild(h("div.tcard.quest", { onclick: function () { UI.open("quest"); } }, [h("div.ico", "👵"), h("div.h", I.T("Hud.QuestNone"))]));
    }
  };

  // ===== Thanh câu cá (ở bến) =====
  UI.fishbarInit = function () {
    var bar = UI.clear(UI.$("fishbar"));
    el.gb = h("button.pick", { onclick: function () { UI.pickConsumable("GroundBait"); } });
    el.bait = h("button.pick", { onclick: function () { UI.pickConsumable("Bait"); } });
    el.zone = h("button.pick", { onclick: UI.pickZone });
    el.bag = h("button.pick", { onclick: function () { UI.open("character", "bag"); } });
    bar.appendChild(el.zone);
    bar.appendChild(el.bag);
    bar.appendChild(el.gb);
    bar.appendChild(el.bait);
    el.hint = UI.$("hint");
  };
  function pickHtml(node, icon, label, value, warn) {
    var key = icon + label + value + warn;
    if (node._k === key) return;
    node._k = key;
    UI.clear(node);
    node.classList.toggle("warn", !!warn);
    node.appendChild(h("span.i", icon));
    node.appendChild(h("div", [h("div.n", label), h("div.c", value)]));
  }
  UI.fishbarFrame = function () {
    var onDock = UI.current() === "dock" && !game.rt.fight;
    UI.$("fishbar").hidden = !onDock || (game.rt.session && game.rt.session.state === "Reeling");
    var d = game.data;
    var zone = game.zone();
    var gb = game.pickOwned("GroundBait", UI.prefs.groundBait, zone);
    var chum = game.rt.chum;
    pickHtml(el.gb, gb ? A.itemIcon(gb) : "🥣", I.T("Web.GroundBait") + (chum ? " 🫧" + Math.ceil(chum.expiresAt - game.now) + "s" : ""),
      gb ? I.N(gb) + " x" + game.count(gb.Id) : I.T("Web.None"), !gb && !chum);
    var attached = G.Items[d.AttachedBait];
    var bait = attached || game.pickOwned("Bait", UI.prefs.bait);
    pickHtml(el.bait, "🪱", I.T("Web.Bait") + (attached ? " ✓" : ""), bait ? I.N(bait) + (attached ? "" : " x" + game.count(bait.Id)) : I.T("Web.None"), !bait);
    pickHtml(el.zone, "🧭", I.T("Web.Zone"), I.N(zone), false);
    pickHtml(el.bag, "🧺", I.T("Web.Bag"), d.FishBag.length + "/" + C.FishBagCapacity, d.FishBag.length >= C.FishBagCapacity);
    var s = game.rt.session, hint = "";
    if (onDock) {
      if (game.rt.auto) hint = game.rt.chum && !d.AttachedBait ? I.T("Web.AutoAttach") : I.T("Web.AutoGroundBait");
      else if (s && s.state === "Waiting") hint = I.T("Web.Waiting") + " · " + I.T("Web.TapToCancel");
      else if (!s) {
        var p = game.castProblem();
        hint = p ? I.T.apply(null, p) : game.isPooping() ? I.T("Gather.PoopBusy") : "👆 " + I.T("Web.TapWater");
      }
    }
    el.hint.hidden = !hint;
    setText(el.hint, hint);
  };

  // ===== Kéo cá =====
  UI.reelInit = function () {
    var box = UI.clear(UI.$("reel"));
    el.rTitle = h("div.reel-tip", "");
    el.rProg = UI.bar("prog.tall", 0, 1, "");
    el.rTens = UI.bar("tens.tall", 0, 1, "");
    el.rStam = UI.bar("stam.tall", 0, 1, "");
    el.rTip = h("div.reel-tip", "");
    box.appendChild(h("div.reel-bars", [el.rTitle, h("div.lbl", ["🎣 " + I.T("Fishing.Progress")]), el.rProg, h("div.lbl", ["🪢 " + I.T("Fishing.Tension")]), el.rTens, h("div.lbl", ["💪 " + I.T("Fishing.Stamina")]), el.rStam, el.rTip]));
    el.hold = h("button", I.T("Web.HoldToReel"));
    el.hold.id = "holdbtn";
    var down = function (e) { e.preventDefault(); game.reelHold(true); el.hold.classList.add("down"); };
    var up = function (e) { if (e) e.preventDefault(); game.reelHold(false); el.hold.classList.remove("down"); };
    el.hold.addEventListener("pointerdown", down);
    el.hold.addEventListener("pointerup", up);
    el.hold.addEventListener("pointercancel", up);
    el.hold.addEventListener("pointerleave", up);
    el.hold.addEventListener("contextmenu", function (e) { e.preventDefault(); });
    box.appendChild(el.hold);
  };
  UI.reelFrame = function () {
    var s = game.rt.session;
    var on = !!(s && s.state === "Reeling");
    UI.$("reel").hidden = !on;
    if (!on) return;
    var r = s.reel, sp = G.Fish[s.fish.Species];
    setText(el.rTitle, I.T("Fishing.ReelTitle", I.N(G.rarity(s.fish.Tier))));
    el.rTitle.style.color = G.rarity(s.fish.Tier).Color;
    UI.setBar(el.rProg, r.Progress, 1, Math.round(r.Progress * 100) + "%");
    UI.setBar(el.rTens, r.Tension, 1, Math.round(r.Tension * 100) + "%");
    UI.setBar(el.rStam, r.Stamina, r.Params.StaminaMax, Math.ceil(r.Stamina) + "");
    var tip = "", bad = false;
    if (game.now < s.reelStartAt) tip = I.T("Fishing.BiteFlash");
    else if (r.Thrashing && game.rt.holding) { tip = I.T("Fishing.HintThrash"); bad = true; }
    else if (r.Tension > 0.75 && game.rt.holding) { tip = I.T("Fishing.HintDanger"); bad = true; }
    else if (r.Stamina < r.Params.StaminaMax * 0.25 && game.rt.holding) { tip = I.T("Fishing.HintTired"); bad = true; }
    else if (r.Thrashing) tip = "🐟 ~~~";
    else tip = game.rt.holding ? "⬆⬆⬆" : I.T("Web.HoldToReel");
    setText(el.rTip, tip);
    el.rTip.classList.toggle("bad", bad);
  };

  // ===== Giao tranh =====
  UI.combatInit = function () {
    var box = UI.clear(UI.$("combat"));
    el.foeName = h("div.nm", "");
    el.foeHp = UI.bar("hp.tall", 1, 1, "");
    el.myHp = UI.bar("hp", 1, 1, "");
    el.myMana = UI.bar("mana", 1, 1, "");
    el.windup = h("div.windup", "");
    box.appendChild(h("div.foe", [el.foeName, el.foeHp, h("div.me-bars", [el.myHp, el.myMana]), el.windup]));
    box.appendChild(h("button.dodge.l", { onpointerdown: function (e) { e.preventDefault(); game.dodgeBy(-1); } }, "◀"));
    box.appendChild(h("button.dodge.r", { onpointerdown: function (e) { e.preventDefault(); game.dodgeBy(1); } }, "▶"));
    el.skills = {};
    var row = h("div.skills");
    G.D.Skills.List.forEach(function (s, i) {
      var cd = h("div.cd"), cdt = h("div.cdt", ""), mana = h("div.m", s.ManaCost ? String(s.ManaCost) : "");
      var b = h("button.sk", { onpointerdown: function (e) { e.preventDefault(); game.useSkill(s.Id); }, title: I.N(s) }, [h("div.k", String(i + 1)), SKILL_ICON[s.Id] || "✦", mana, cd, cdt]);
      el.skills[s.Id] = { b: b, cd: cd, cdt: cdt, m: mana };
      row.appendChild(b);
    });
    el.potion = h("button.sk", { onpointerdown: function (e) { e.preventDefault(); game.usePotion(); } }, [h("div.k", "H"), "🧪", h("div.m", ""), h("div.cd"), h("div.cdt", "")]);
    row.appendChild(el.potion);
    box.appendChild(row);
    box.appendChild(h("div.cbtns", [h("button.btn.alt.small", { onclick: function () { game.flee(); } }, I.T("Combat.Flee"))]));
  };
  UI.combatFrame = function () {
    var f = game.rt.fight;
    UI.$("combat").hidden = !f;
    document.body.classList.toggle("fighting", !!f);
    if (!f) return;
    var der = game.derived(), now = game.now;
    setText(el.foeName, I.N(f.species) + " · Lv." + f.fish.Level + " · " + I.N(G.rarity(f.fish.Tier)));
    el.foeName.style.color = G.rarity(f.fish.Tier).Color;
    UI.setBar(el.foeHp, f.hp, f.maxHp, I.num(f.hp) + " / " + I.num(f.maxHp));
    UI.setBar(el.myHp, game.rt.hp, der.MaxHP, "❤ " + Math.ceil(game.rt.hp) + " / " + der.MaxHP);
    UI.setBar(el.myMana, f.mana, f.maxMana, "💧 " + Math.floor(f.mana) + " / " + f.maxMana);
    var p = f.pending;
    el.windup.hidden = !p;
    if (p) {
      setText(el.windup, p.attack.Unavoidable ? I.T("Combat.WindupUnavoidable", I.N(p.attack)) : I.T("Combat.Windup", I.N(p.attack)));
      el.windup.classList.toggle("un", !!p.attack.Unavoidable);
    }
    var paused = now < f.pausedUntil;
    G.D.Skills.List.forEach(function (s) {
      var e = el.skills[s.Id];
      var locked = game.data.Level < s.UnlockLevel;
      var left = Math.max(0, (game.rt.skillCd[s.Id] || 0) - now);
      e.b.classList.toggle("locked", locked);
      e.b.classList.toggle("nomana", !locked && f.mana + 0.01 < (s.ManaCost || 0));
      e.b.classList.toggle("ready", !locked && left <= 0 && !paused && f.mana + 0.01 >= (s.ManaCost || 0));
      e.cd.style.height = (left > 0 ? (left / s.Cooldown) * 100 : 0) + "%";
      setText(e.cdt, locked ? "🔒" + s.UnlockLevel : left > 0 ? left.toFixed(left < 3 ? 1 : 0) : "");
      e.m.hidden = locked;
    });
    var pleft = Math.max(0, game.rt.potionReadyAt - now);
    var pots = game.count("Potion_Small") + game.count("Potion_Large");
    var pc = el.potion.children; // [phím, số bình, lớp hồi chiêu, số giây]
    setText(pc[1], String(pots));
    pc[2].style.height = (pleft > 0 ? (pleft / C.Combat.PotionCooldown) * 100 : 0) + "%";
    setText(pc[3], pleft > 0 ? pleft.toFixed(0) : "");
    el.potion.classList.toggle("locked", pots === 0);
  };
})(typeof window !== "undefined" ? window : globalThis);
