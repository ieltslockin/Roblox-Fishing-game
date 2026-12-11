// Các bảng: tiệm Ông Tư, bàn chế tạo, phân & lúa, Bà Năm, tập luyện, nhân vật; menu, góp ý, bảng dev.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var I = G.I18n, A = G.Art, F = G.F, C = G.C;
  var UI = G.UI, h = UI.h;
  var game;
  var cur = "dock";
  var tabs = {};
  var lastRender = 0;
  UI.prefs = { groundBait: null, bait: null };

  UI.panelsInit = function (g) {
    game = g;
    cur = "dock";
    UI.renderPanel();
  };
  UI.current = function () { return cur; };

  // ===== Mở chỗ =====
  var INTERACT = { shop: "Shop", craft: "Craft", quest: "Quest", training: "Training", farm: "Gather" };
  UI.open = function (place, tab) {
    if (place === cur && !tab) place = "dock";
    if (game.rt.fight || (game.rt.session && game.rt.session.state === "Reeling")) {
      UI.toast(I.T("Teleport.Busy"), "Error");
      return false;
    }
    if (place !== cur && (game.rt.session || game.rt.auto)) game.cancelFishing();
    if (place !== "character") game.goTo(place === "dock" ? "dock" : place);
    cur = place;
    if (tab) tabs[place] = tab;
    if (INTERACT[place]) game.interact(INTERACT[place]);
    var scroll = UI.$("panel").querySelector(".pb");
    if (scroll) scroll.scrollTop = 0;
    UI.renderPanel(true);
    return true;
  };
  // Nút 📍: dịch chuyển (sự kiện Teleported như bản Roblox) rồi mở chỗ đó
  UI.go = function (place, destination) {
    if (UI.open(place) && destination) game.fire("Teleported", destination);
  };

  UI.refresh = function (force) {
    var now = Date.now();
    if (!force && now - lastRender < 200) { UI.pending = true; return; }
    UI.pending = false;
    lastRender = now;
    UI.renderPanel();
  };
  UI.tickPanel = function () {
    if (UI.pending && Date.now() - lastRender >= 200) UI.refresh(true);
    if ((cur === "farm" || cur === "training") && Date.now() - lastRender > 1000) UI.refresh(true);
  };

  var TITLES = {
    shop: function () { return I.T("Shop.Title"); },
    craft: function () { return I.T("Crafting.WindowTitle"); },
    farm: function () { return "🌾 " + I.T("Web.PlaceFarm"); },
    quest: function () { return I.T("Quest.Title"); },
    training: function () { return I.T("Training.WindowTitle"); },
    character: function () { return I.T("Character.WindowTitle"); },
  };

  UI.renderPanel = function () {
    var p = UI.$("panel");
    document.body.classList.toggle("panel-open", cur !== "dock");
    if (cur === "dock") { p.hidden = true; UI.clear(p); return; }
    p.hidden = false;
    var old = p.querySelector(".pb");
    var scroll = old ? old.scrollTop : 0;
    UI.clear(p);
    p.appendChild(h("div.ph", [h("h2", TITLES[cur]()), h("button.x", { onclick: function () { UI.open("dock"); }, "aria-label": "close" }, "✕")]));
    var body = h("div.pb");
    var spec = RENDER[cur](body);
    if (spec && spec.tabs) {
      var row = h("div.tabs");
      spec.tabs.forEach(function (t) {
        row.appendChild(h("button.tab" + (t.id === spec.active ? ".on" : ""), { onclick: function () { tabs[cur] = t.id; UI.renderPanel(); var b = UI.$("panel").querySelector(".pb"); if (b) b.scrollTop = 0; } }, t.label));
      });
      p.appendChild(row);
    }
    p.appendChild(body);
    body.scrollTop = scroll;
  };

  function tabOf(place, list) {
    var t = tabs[place];
    if (!list.some(function (x) { return x.id === t; })) t = list[0].id;
    tabs[place] = t;
    return t;
  }
  function itemCard(item, desc, buttons, opts) {
    opts = opts || {};
    return h("div.card" + (opts.sel ? ".sel" : "") + (opts.dim ? ".dim" : ""), [
      h("div.ic", A.itemIcon(item)),
      h("div.bd", [h("div.nm", I.N(item) + (opts.count ? " x" + I.num(opts.count) : "")), desc ? h("div.ds", desc) : null]),
      buttons,
    ]);
  }
  function fishCard(f, buttons) {
    var sp = G.Fish[f.Species];
    return h("div.card", [
      h("div.ic", h("img", { src: A.fishIcon(sp, 56), alt: "" })),
      h("div.bd", [h("div.nm", I.N(sp)), h("div.ds", ["Lv." + f.Level + " · " + I.weight(f.Weight) + " ", UI.rarityTag(f.Tier)])]),
      buttons,
    ]);
  }
  function price(item) {
    return (item.Currency === "Pearls" ? "💎 " : "🪙 ") + I.num(item.Price);
  }
  function gearStats(item) {
    var parts = [];
    if (item.ATK) parts.push(I.T("Shop.StatAtk", item.ATK));
    if (item.Type === "Rod") parts.push(I.T("Shop.StatReel", item.ReelPower));
    if (item.Type === "Hook") parts.push(I.T("Shop.StatHook", I.N(G.rarity(item.Tier))));
    if (item.TensionResist) parts.push(I.T("Shop.StatTension", Math.round(item.TensionResist * 100)));
    if (item.HP) parts.push(I.T("Shop.StatHP", item.HP));
    if (item.Defense) parts.push("🛡 " + item.Defense);
    if (item.Stats) Object.keys(item.Stats).forEach(function (s) { parts.push(C.StatInfo[s].Icon + "+" + item.Stats[s]); });
    if (item.Luck) parts.push(I.T("Shop.StatLuck", item.Luck));
    if (item.BiteSpeed && item.Type === "Bait") parts.push(I.T("Shop.StatBite", Math.round(item.BiteSpeed * 100)));
    return parts.join(" · ");
  }
  function gearButton(item) {
    var eq = game.data.Equipped[item.Type] === item.Id;
    if (game.count(item.Id) > 0) {
      return eq ? h("button.btn.alt.small.off", I.T("Web.Equipped")) : h("button.btn.green.small", { onclick: function () { game.equip(item.Id); } }, I.T("Web.Equip"));
    }
    var can = (game.data[item.Currency] || 0) >= item.Price;
    return h("button.btn.small" + (item.Currency === "Pearls" ? ".violet" : "") + (can ? "" : ".off"), { onclick: function () { game.buy(item.Id); } }, price(item));
  }

  var RENDER = {};

  // ===== Tiệm Ông Tư =====
  RENDER.shop = function (body) {
    var list = [
      { id: "sell", label: "🪙 " + I.T("Shop.TabSell") },
      { id: "Rod", label: "🎣 " + I.T("Shop.TabRod") },
      { id: "Hook", label: "🪝 " + I.T("Shop.TabHook") },
      { id: "gear", label: "🦺 " + I.T("Shop.TabGear") },
      { id: "cons", label: "🪱 " + I.T("Shop.TabConsumables") },
      { id: "skills", label: "⚔️ " + I.T("Shop.TabSkills") },
      { id: "essence", label: "💎 " + I.T("Shop.TabEssence") },
    ];
    var t = tabOf("shop", list);
    var d = game.data, mult = game.derived().SellMultiplier;
    var rodId = d.Equipped.Rod;
    if (rodId && d.BrokenRods[rodId]) {
      var rod = G.Items[rodId];
      body.appendChild(h("div.note", [h("div.row", [h("div.grow", [I.T("Shop.RodBroken", I.N(rod)), h("div.muted", I.T("Shop.RodBrokenDesc"))]),
        h("button.btn.red", { onclick: function () { game.repairRod(); } }, rod.RepairCost ? I.T("Shop.Repair", I.num(rod.RepairCost) + " 🪙") : I.T("Shop.RepairFree"))])]));
    }
    if (t === "sell") {
      var total = 0;
      d.FishBag.forEach(function (f) { total += F.fishPrice(G.Fish[f.Species], f.Weight, mult); });
      body.appendChild(h("div.row", [
        h("div.grow", [h("div.big", "🧺 " + d.FishBag.length + "/" + C.FishBagCapacity), h("div.muted", "≈ " + I.num(total) + " 🪙 · x" + mult.toFixed(2))]),
        h("button.btn.green" + (d.FishBag.length ? "" : ".off"), { onclick: function () { game.sellFish("ALL"); } }, I.T("Web.SellAll") + " +" + I.num(total) + " 🪙"),
      ]));
      if (game.count("Junk_Shoe") > 0) {
        body.appendChild(h("div.grid", { style: "margin-top:8px" }, [itemCard(G.Items.Junk_Shoe, "", h("button.btn.small", { onclick: function () { game.sellItem("Junk_Shoe", "ALL"); } }, I.T("Web.SellAll")), { count: game.count("Junk_Shoe") })]));
      }
      var g = h("div.grid", { style: "margin-top:8px" });
      d.FishBag.slice().sort(function (a, b) { return b.Tier - a.Tier || b.Weight - a.Weight; }).forEach(function (f) {
        g.appendChild(fishCard(f, h("button.btn.small", { onclick: function () { game.sellFish(f.Uid); } }, "+" + I.num(F.fishPrice(G.Fish[f.Species], f.Weight, mult)))));
      });
      body.appendChild(g);
      if (!d.FishBag.length) body.appendChild(h("p.muted", I.T("Server.NoFishToSell")));
    } else if (t === "Rod" || t === "Hook") {
      if (t === "Hook") body.appendChild(h("div.note", I.T("Shop.HookHint")));
      var g2 = h("div.grid");
      G.ItemsByType[t].forEach(function (item) {
        g2.appendChild(itemCard(item, I.T("Shop.TierName", item.Tier, "") + " " + gearStats(item), gearButton(item), { sel: d.Equipped[t] === item.Id }));
      });
      body.appendChild(g2);
    } else if (t === "gear") {
      var g3 = h("div.grid");
      G.ItemsByType.Armor.concat(G.ItemsByType.Charm).forEach(function (item) {
        g3.appendChild(itemCard(item, gearStats(item), gearButton(item), { sel: d.Equipped[item.Type] === item.Id }));
      });
      body.appendChild(g3);
    } else if (t === "cons") {
      body.appendChild(h("div.note", I.T("Shop.GroundBaitNote")));
      var g4 = h("div.grid");
      G.ItemsByType.Bait.filter(function (i) { return i.Price; }).concat(G.ItemsByType.Potion).forEach(function (item) {
        var btns = h("div", { style: "display:grid;gap:4px" }, [1, 10].map(function (n) {
          var can = d.Coins >= item.Price * n;
          return h("button.btn.small" + (can ? "" : ".off"), { onclick: function () { game.buy(item.Id, n); } }, "x" + n + " " + I.num(item.Price * n));
        }));
        g4.appendChild(itemCard(item, gearStats(item) || I.Desc(item), btns, { count: game.count(item.Id) }));
      });
      body.appendChild(g4);
    } else if (t === "skills") {
      var g5 = h("div.grid");
      G.D.Skills.List.forEach(function (s) {
        var lvl = d.SkillLevels[s.Id] || 1;
        var locked = d.Level < s.UnlockLevel;
        var form = F.formFor(s, lvl);
        var btn;
        if (locked) btn = h("button.btn.alt.small.off", I.T("Web.Locked", s.UnlockLevel));
        else if (lvl >= C.SkillMaxLevel) btn = h("button.btn.alt.small.off", I.T("Shop.MaxedOut"));
        else {
          var cost = F.skillUpgradeCost(s.Id, lvl);
          btn = h("button.btn.small" + (d.Coins >= cost ? "" : ".off"), { onclick: function () { game.upgradeSkill(s.Id); } }, "⬆ " + I.num(cost));
        }
        g5.appendChild(h("div.card" + (locked ? ".dim" : ""), [
          h("div.ic", UI.SKILL_ICON[s.Id]),
          h("div.bd", [h("div.nm", I.N(s) + " · " + lvl + "/" + C.SkillMaxLevel), h("div.ds", (form[0] ? "✦ " + I.N(form[0]) + " · " : "") + I.T("Shop.SkillDesc", I.Desc(s), Math.round((F.skillLevelMultiplier(lvl) - 1) * 100)))]),
          btn,
        ]));
      });
      body.appendChild(g5);
    } else if (t === "essence") {
      body.appendChild(h("div.note", I.T("Web.PearlsOnlyRobux")));
      var cost2 = F.essenceCost(d.EssenceCount);
      var g6 = h("div.grid");
      C.StatOrder.forEach(function (stat) {
        var info = C.StatInfo[stat];
        var capped = d.Essence[stat] >= C.EssenceMaxPerStat * C.EssenceAmount;
        g6.appendChild(h("div.card", [h("div.ic", info.Icon), h("div.bd", [h("div.nm", I.N(info) + " +" + d.Essence[stat]), h("div.ds", I.T("Shop.EssenceStatDesc", "", d.Essence[stat] / C.EssenceAmount, C.EssenceMaxPerStat))]),
          h("button.btn.violet.small" + (capped || d.Pearls < cost2 ? ".off" : ""), { onclick: function () { game.buyEssence(stat); } }, "+" + C.EssenceAmount + " 💎" + cost2)]));
      });
      body.appendChild(g6);
    }
    return { tabs: list, active: t };
  };

  // ===== Bàn chế tạo =====
  RENDER.craft = function (body) {
    var list = [
      { id: "gut", label: "🔪 " + I.T("Crafting.TabGut") },
      { id: "GroundBait", label: "🥣 " + I.T("Crafting.TabGroundBait") },
      { id: "Bait", label: "🪱 " + I.T("Crafting.TabBait") },
    ];
    var t = tabOf("craft", list);
    var d = game.data;
    if (t === "gut") {
      body.appendChild(h("div.note", I.T("Crafting.GutInfo")));
      body.appendChild(h("div.row", [h("div.grow.big", "🧺 " + d.FishBag.length + "/" + C.FishBagCapacity), h("button.btn.red" + (d.FishBag.length ? "" : ".off"), { onclick: function () { game.gut("ALL"); } }, I.T("Crafting.GutAll"))]));
      var g = h("div.grid", { style: "margin-top:8px" });
      d.FishBag.slice().sort(function (a, b) { return b.Tier - a.Tier; }).forEach(function (f) {
        var sp = G.Fish[f.Species];
        g.appendChild(fishCard(f, h("button.btn.small", { onclick: function () { game.gut(f.Uid); } }, "🔪 " + F.gutYield(sp, f.Weight) + " " + A.itemIcon(G.Items["Material_" + f.Tier]))));
      });
      body.appendChild(g);
      var mats = G.ItemsByType.Material.filter(function (m) { return game.count(m.Id) > 0; });
      if (mats.length) {
        body.appendChild(h("div.sec", I.T("Crafting.TabMaterials")));
        var g2 = h("div.grid");
        mats.forEach(function (m) { g2.appendChild(itemCard(m, I.T("Shop.TierName", m.Tier, ""), null, { count: game.count(m.Id) })); });
        body.appendChild(g2);
      }
    } else {
      var q = F.craftQualityChances(game.derived().Luck);
      body.appendChild(h("div.note", (t === "GroundBait" ? "🫧 " : "🪱 ") + "★ " + Math.round(q[0] * 100) + "% · ★★ " + Math.round(q[1] * 100) + "% (🍀 " + game.derived().Luck + ")"));
      var g3 = h("div.grid");
      G.D.Recipes.filter(function (r) { return G.Items[r.Output.ItemId].Type === t; }).forEach(function (r) {
        var out = G.Items[r.Output.ItemId];
        var can = game.craftable(r);
        var inputs = r.Inputs.map(function (inp) {
          var have = game.count(inp.ItemId);
          return h("span", { style: "color:" + (have >= inp.Count ? "#8ef0b0" : "#ff9a9a") }, A.itemIcon(G.Items[inp.ItemId]) + " " + I.N(G.Items[inp.ItemId]) + " " + have + "/" + inp.Count + "  ");
        });
        var btns = h("div", { style: "display:grid;gap:4px" }, [
          h("button.btn.small" + (can >= 1 ? "" : ".off"), { onclick: function () { game.craft(r.Id, 1); } }, I.T("Web.Craft") + " → " + r.Output.Count),
          can > 1 ? h("button.btn.alt.small", { onclick: function () { game.craft(r.Id, can); } }, "x" + can) : null,
        ]);
        g3.appendChild(h("div.card" + (can ? "" : ".dim"), [h("div.ic", A.itemIcon(out)), h("div.bd", [h("div.nm", I.N(out) + " (" + game.count(out.Id) + ")"), h("div.ds", inputs)]), btns]));
      });
      body.appendChild(g3);
    }
    return { tabs: list, active: t };
  };

  // ===== Nhà xí & ruộng lúa =====
  RENDER.farm = function (body) {
    var gt = game.rt.gather, now = game.now;
    var wasteText;
    if (game.isPooping()) wasteText = I.T("Gather.PoopFallback", Math.ceil(gt.poopUntil - now));
    else if (now >= gt.outhouseReady) wasteText = "💩 +" + C.Gathering.OuthouseYield;
    else if (now >= gt.poopReady) wasteText = I.T("Gather.PromptPoopAction") + " 🚽";
    else wasteText = "⏳ " + Math.ceil(Math.min(gt.outhouseReady, gt.poopReady) - now) + "s";
    var ready = !game.isPooping() && (now >= gt.outhouseReady || now >= gt.poopReady);
    body.appendChild(h("div.grid", [
      h("button.bigbtn" + (ready ? "" : ".wait"), { onclick: function () { game.outhouse(); UI.refresh(true); } }, ["🚽", h("small", I.T("Web.Outhouse") + " · " + wasteText + " · 💩 x" + game.count("Waste"))]),
    ]));
    body.appendChild(h("div.sec", "🌾 " + I.T("Web.Wheat") + " · x" + game.count("Wheat")));
    var g = h("div.grid", { style: "grid-template-columns:repeat(auto-fill,minmax(110px,1fr))" });
    gt.wheat.forEach(function (at, i) {
      var left = Math.ceil(at - now);
      g.appendChild(h("button.bigbtn" + (left > 0 ? ".wait" : ""), { onclick: function () { game.harvestWheat(i); UI.refresh(true); } }, [left > 0 ? "🌱" : "🌾", h("small", left > 0 ? left + "s" : "+" + C.Gathering.WheatYield)]));
    });
    body.appendChild(g);
    body.appendChild(h("div.note", { style: "margin-top:10px" }, [I.T("Web.HowGetGroundBait"), " ", h("button.btn.small", { onclick: function () { UI.go("craft", "Craft"); } }, "🔨 " + I.T("Web.PlaceCraft"))]));
  };

  // ===== Bà Năm =====
  RENDER.quest = function (body) {
    var d = game.data;
    var wrap = h("div.row", { style: "align-items:flex-start" });
    wrap.appendChild(h("div.npc", "👵"));
    var col = h("div.grow");
    wrap.appendChild(col);
    body.appendChild(wrap);
    if (!d.Tutorial.Done) {
      col.appendChild(h("p", I.T("Server.QuestNeedTutorial")));
      var step = game.tutorialStep();
      if (step && !d.Tutorial.Started) col.appendChild(h("button.btn", { onclick: function () { game.tutorialStart(); UI.open("dock"); } }, I.T("Web.Start")));
      return;
    }
    var def = game.questActiveDef();
    var offer = game.questOffer();
    var q = def || offer;
    var done = def && game.questComplete();
    col.appendChild(h("p.muted", I.T(done ? "Quest.GreetingDone" : def ? "Quest.GreetingBusy" : q.Id === "Bounty" ? "Quest.GreetingBounty" : "Quest.GreetingOffer")));
    col.appendChild(h("div.big", I.field(q, "Title")));
    col.appendChild(h("p", I.field(q, "Desc")));
    var target = F.targetOf(q.Objective);
    if (def) col.appendChild(UI.bar("xp.tall", d.Quests.Active.Progress, target, I.num(d.Quests.Active.Progress) + " / " + I.num(target)));
    var rewards = [];
    if (q.Reward.Coins) rewards.push(I.T("Quest.RewardCoins", I.num(q.Reward.Coins)));
    if (q.Reward.Items) Object.keys(q.Reward.Items).forEach(function (id) { rewards.push(A.itemIcon(G.Items[id]) + " " + I.T("Quest.RewardItem", I.N(G.Items[id]), q.Reward.Items[id])); });
    col.appendChild(h("p", "🎁 " + rewards.join(" · ")));
    if (!def) col.appendChild(h("button.btn.green", { onclick: function () { game.questAccept(); } }, I.T("Quest.Accept")));
    else if (done) col.appendChild(h("button.btn.green", { onclick: function () { game.questTurnIn(); } }, I.T("Quest.TurnIn")));
    else col.appendChild(h("button.btn.alt.off", I.T("Quest.InProgress")));
    col.appendChild(h("p.muted", I.T("Quest.Chain", Math.min(d.Quests.ChainIndex - 1, G.D.Quests.Chain.length), G.D.Quests.Chain.length, d.Quests.BountiesDone)));
  };

  // ===== Tập luyện =====
  var trainPick = [];
  RENDER.training = function (body) {
    var list = C.Training.FacilityOrder.map(function (id) { var f = C.Training.Facilities[id]; return { id: id, label: f.Icon + " " + I.N(f) }; });
    var t = tabOf("training", list);
    var d = game.data, fac = C.Training.Facilities[t], act = d.Training.Active;
    var st = game.dailyStatus();
    var reset = F.secondsUntilReset(game.unixTime());
    if (act) {
      var k = act.Elapsed / C.Training.Duration;
      var left = Math.ceil(C.Training.Duration - act.Elapsed);
      var af = C.Training.Facilities[act.Facility];
      body.appendChild(h("div.big", { style: "text-align:center" }, I.T("Training.Active", af.Icon + " " + I.N(af))));
      body.appendChild(h("div.ring", { style: "background:conic-gradient(var(--green) " + k * 360 + "deg, rgba(255,255,255,.12) 0)" },
        h("div", { style: "background:var(--panel);width:110px;height:110px;border-radius:50%;display:flex;align-items:center;justify-content:center" }, Math.floor(left / 60) + ":" + ("0" + (left % 60)).slice(-2))));
      body.appendChild(h("p", { style: "text-align:center" }, act.Stats.map(function (s) { return C.StatInfo[s].Icon + " " + I.N(C.StatInfo[s]) + " +" + C.Training.PercentPerSession + "%"; }).join("  ·  ")));
      body.appendChild(h("p.muted", { style: "text-align:center" }, I.T("Web.TrainKeep")));
      body.appendChild(h("div.row", { style: "justify-content:center" }, h("button.btn.red.small", { onclick: function () { game.trainingCancel(); } }, I.T("Training.CancelButton"))));
      return { tabs: list, active: t };
    }
    body.appendChild(h("div.note", I.T("Training.Intro", I.Desc(fac), C.Training.StatsPerSession, Math.floor(C.Training.Duration / 60), C.Training.PercentPerSession, C.Training.MaxPercent)));
    var g = h("div.grid", { style: "grid-template-columns:repeat(auto-fill,minmax(150px,1fr))" });
    C.StatOrder.forEach(function (stat) {
      var info = C.StatInfo[stat], sel = trainPick.indexOf(stat) >= 0, maxed = (d.Trained[stat] || 0) >= C.Training.MaxPercent;
      g.appendChild(h("button.card" + (sel ? ".sel" : "") + (maxed ? ".dim" : ""), { onclick: function () {
        if (maxed) return;
        var i = trainPick.indexOf(stat);
        if (i >= 0) trainPick.splice(i, 1);
        else { trainPick.push(stat); if (trainPick.length > 2) trainPick.shift(); }
        UI.renderPanel();
      } }, [h("div.ic", info.Icon), h("div.bd", [h("div.nm", I.N(info)), h("div.ds", "+" + (d.Trained[stat] || 0) + "% / " + C.Training.MaxPercent + "%")]), sel ? "✓" : ""]));
    });
    body.appendChild(g);
    var cost = F.trainingCost(d.Level);
    var canStart = trainPick.length === 2 && st[0] < st[1] && d.Coins >= cost;
    body.appendChild(h("div.row", { style: "margin-top:10px" }, [
      h("div.grow.muted", I.T("Training.DailyStatus", st[0], st[1], game.isPremium() ? I.T("Training.PremiumTag") : "", Math.floor(reset / 3600), Math.floor((reset % 3600) / 60))),
      h("button.btn.green" + (canStart ? "" : ".off"), { onclick: function () { if (trainPick.length === 2 && game.trainingStart(t, trainPick[0], trainPick[1])) trainPick = []; } }, I.T("Training.StartButton", I.num(cost) + " 🪙")),
    ]));
    return { tabs: list, active: t };
  };

  // ===== Nhân vật =====
  RENDER.character = function (body) {
    var d = game.data;
    var list = [
      { id: "stats", label: "📊 " + I.T("Web.Stats") + (d.StatPoints ? " (+" + d.StatPoints + ")" : "") },
      { id: "gear", label: "🎣 " + I.T("Web.Gear") },
      { id: "items", label: "🎒 " + I.T("Web.ItemsTab") },
      { id: "bag", label: "🧺 " + I.T("Web.BagTab") },
      { id: "skills", label: "⚔️ " + I.T("Web.Skills") },
      { id: "codex", label: "📖 " + I.T("Web.Codex") },
    ];
    var t = tabOf("character", list);
    var der = game.derived(), br = F.statBreakdown(d);
    if (t === "stats") {
      body.appendChild(h("div.row", [h("div.big", I.T("Common.LevelShort", d.Level)), h("div.grow", UI.bar("xp.tall", d.XP, F.xpToNext(d.Level), I.num(d.XP) + " / " + I.num(F.xpToNext(d.Level)))), d.StatPoints ? h("span.pts", "+" + d.StatPoints) : null]));
      var g = h("div.grid", { style: "margin-top:8px" });
      C.StatOrder.forEach(function (stat) {
        var info = C.StatInfo[stat], b = br[stat];
        g.appendChild(h("div.card", [h("div.ic", info.Icon), h("div.bd", [h("div.nm", I.N(info) + " " + b.Total), h("div.ds", I.T("Character.StatBreakdown", b.Base, b.Essence, b.Gear, b.Percent))]),
          h("div", { style: "display:grid;gap:4px" }, [
            h("button.plus", { disabled: d.StatPoints <= 0, onclick: function () { game.allocateStat(stat, 1); } }, "＋"),
            d.StatPoints > 1 ? h("button.btn.alt.small", { onclick: function () { game.allocateStat(stat, d.StatPoints); } }, "+" + d.StatPoints) : null,
          ])]));
      });
      body.appendChild(g);
      body.appendChild(h("div.note", { style: "margin-top:10px;white-space:pre-line" }, [
        "⚔ " + der.ATK + "   ❤ " + der.MaxHP + "   🛡 " + der.Defense + " (-" + Math.round(der.DamageReduction * 100) + "%)   💪 " + der.MaxStamina + "   💧 " + der.MaxMana + " (+" + der.ManaRegen.toFixed(1) + "/s)   🍀 " + der.Luck + "   ✨ x" + der.SellMultiplier.toFixed(2),
      ]));
    } else if (t === "gear") {
      var g2 = h("div.grid");
      G.D.Items.Slots.forEach(function (slot) {
        var item = G.Items[d.Equipped[slot]];
        g2.appendChild(h("div.card.sel", [h("div.ic", item ? A.itemIcon(item) : "▫️"), h("div.bd", [h("div.nm", I.T("Common.Slot" + slot)), h("div.ds", item ? I.N(item) + (d.BrokenRods[item.Id] ? I.T("Character.Broken") : "") : I.T("Character.Empty"))])]));
      });
      body.appendChild(g2);
      body.appendChild(h("div.sec", I.T("Web.Owned")));
      var g3 = h("div.grid");
      G.D.Items.List.filter(function (i) { return G.isGear(i) && game.count(i.Id) > 0; }).forEach(function (item) {
        g3.appendChild(itemCard(item, gearStats(item), gearButton(item), { count: item.Type === "Rod" ? game.count(item.Id) : 0, sel: d.Equipped[item.Type] === item.Id }));
      });
      body.appendChild(g3);
      body.appendChild(h("button.btn.small", { style: "margin-top:8px", onclick: function () { UI.open("shop", "Rod"); } }, I.T("Character.GoShop")));
    } else if (t === "items") {
      var groups = ["Bait", "GroundBait", "Potion", "Material", "Gathered", "Junk"];
      var any = false;
      groups.forEach(function (type) {
        var items = (G.ItemsByType[type] || []).filter(function (i) { return game.count(i.Id) > 0; });
        if (!items.length) return;
        any = true;
        body.appendChild(h("div.sec", I.T("Common.Type" + type)));
        var gg = h("div.grid");
        items.forEach(function (item) {
          var btn = null;
          if (type === "Bait") btn = d.AttachedBait === item.Id ? null : h("button.btn.small", { onclick: function () { game.attachBait(item.Id); } }, "🪝");
          if (type === "GroundBait") btn = h("button.btn.small" + (UI.prefs.groundBait === item.Id ? ".green" : ""), { onclick: function () { UI.setPref("groundBait", item.Id); UI.renderPanel(); } }, UI.prefs.groundBait === item.Id ? "✓" : "★");
          if (type === "Potion") btn = h("button.btn.small", { onclick: function () { game.usePotion(); } }, "🧪");
          gg.appendChild(itemCard(item, I.Desc(item), btn, { count: game.count(item.Id) }));
        });
        body.appendChild(gg);
      });
      if (G.Items[d.AttachedBait]) body.appendChild(h("p.muted", I.T("Character.AttachedBait", I.N(G.Items[d.AttachedBait]))));
      if (!any) body.appendChild(h("p.muted", I.T("Character.ItemsEmpty")));
    } else if (t === "bag") {
      body.appendChild(h("p.muted", I.T("Character.BagInfo", d.FishBag.length, C.FishBagCapacity)));
      var g4 = h("div.grid");
      d.FishBag.slice().sort(function (a, b) { return b.Tier - a.Tier; }).forEach(function (f) {
        g4.appendChild(fishCard(f, h("span.gold", "🪙" + I.num(F.fishPrice(G.Fish[f.Species], f.Weight, der.SellMultiplier)))));
      });
      body.appendChild(g4);
    } else if (t === "skills") {
      var g5 = h("div.grid");
      G.D.Skills.List.forEach(function (s, i) {
        var lvl = d.SkillLevels[s.Id] || 1, locked = d.Level < s.UnlockLevel;
        var forms = (s.Forms || []).map(function (f) {
          var open = lvl >= f.UnlockSkillLevel;
          return h("div.ds", { style: open ? "color:#ffe49a" : "" }, (open ? "✦ " : "🔒 ") + I.T("Web.Form", f.Index) + ": " + I.N(f) + (open ? " — " + I.field(f, "Look") : " (Lv." + f.UnlockSkillLevel + ")"));
        });
        g5.appendChild(h("div.card" + (locked ? ".dim" : ""), [h("div.ic", UI.SKILL_ICON[s.Id]), h("div.bd", [
          h("div.nm", "[" + (i + 1) + "] " + I.N(s) + " · " + (locked ? I.T("Web.Locked", s.UnlockLevel) : lvl + "/" + C.SkillMaxLevel)),
          h("div.ds", I.T("Character.SkillDesc", I.Desc(s), s.ManaCost || 0, s.Cooldown, s.Cutscene ? I.T("Character.SkillCutscene") : "")),
          forms,
        ])]));
      });
      body.appendChild(g5);
    } else if (t === "codex") {
      body.appendChild(h("p.muted", I.T("Character.CodexInfo", Object.keys(d.Codex).length, G.D.Fish.length)));
      var g6 = h("div.grid", { style: "grid-template-columns:repeat(auto-fill,minmax(150px,1fr))" });
      G.D.Fish.forEach(function (sp) {
        var best = d.Codex[sp.Id];
        g6.appendChild(h("div.card" + (best ? "" : ".dim"), [
          h("div.ic", best ? h("img", { src: A.fishIcon(sp, 56), alt: "" }) : "❔"),
          h("div.bd", [h("div.nm", best ? I.N(sp) : "???"), h("div.ds", [UI.rarityTag(sp.Tier), best ? " " + I.weight(best) : ""])]),
        ]));
      });
      body.appendChild(g6);
    }
    return { tabs: list, active: t };
  };

  // ===== Chọn mồi / vùng =====
  UI.setPref = function (k, v) {
    UI.prefs[k] = v;
    try { localStorage.setItem("ttcc_prefs", JSON.stringify(UI.prefs)); } catch (e) {}
  };
  UI.loadPrefs = function () {
    try { var p = JSON.parse(localStorage.getItem("ttcc_prefs") || "{}"); UI.prefs.groundBait = p.groundBait || null; UI.prefs.bait = p.bait || null; } catch (e) {}
  };
  UI.howToGet = function (type) {
    return h("div", [
      h("p", I.T(type === "GroundBait" ? "Web.HowGetGroundBait" : "Web.HowGetBait")),
      h("div.row", [
        h("button.btn.small", { onclick: function () { UI.closeModal(); UI.go("farm", "Outhouse"); } }, "🌾 " + I.T("Web.PlaceFarm")),
        h("button.btn.small", { onclick: function () { UI.closeModal(); UI.go("craft", "Craft"); } }, "🔨 " + I.T("Web.PlaceCraft")),
        type === "Bait" ? h("button.btn.small", { onclick: function () { UI.closeModal(); UI.open("shop", "cons"); game.fire("Teleported", "Shop"); } }, "🏪 " + I.T("Web.PlaceShop")) : null,
      ]),
    ]);
  };
  UI.pickConsumable = function (type) {
    var owned = (G.ItemsByType[type] || []).filter(function (i) { return game.count(i.Id) > 0; });
    var g = h("div.grid");
    var attached = game.data.AttachedBait;
    owned.forEach(function (item) {
      var sel = type === "Bait" ? attached === item.Id : UI.prefs.groundBait === item.Id;
      g.appendChild(h("button.card" + (sel ? ".sel" : ""), { onclick: function () {
        UI.setPref(type === "Bait" ? "bait" : "groundBait", item.Id);
        if (type === "Bait" && attached !== item.Id) game.attachBait(item.Id);
        UI.closeModal();
      } }, [h("div.ic", A.itemIcon(item)), h("div.bd", [h("div.nm", I.N(item) + " x" + game.count(item.Id)), h("div.ds", I.Desc(item))])]));
    });
    UI.modal([h("h3", (type === "Bait" ? "🪱 " : "🥣 ") + I.T(type === "Bait" ? "Web.Bait" : "Web.GroundBait")), owned.length ? g : null, UI.howToGet(type),
      h("div.row", h("button.btn.alt", { onclick: UI.closeModal }, I.T("Common.Close")))]);
  };
  UI.pickZone = function () {
    var g = h("div.grid");
    G.ZoneList.forEach(function (z) {
      var locked = game.data.Level < z.RequiredLevel;
      g.appendChild(h("button.card" + (game.rt.zoneId === z.Id ? ".sel" : "") + (locked ? ".dim" : ""), { onclick: function () { if (game.setZone(z.Id)) UI.closeModal(); } },
        [h("div.ic", z.Id === "Abyss" ? "🌑" : z.Id === "OpenSea" ? "🌊" : "⚓"), h("div.bd", [h("div.nm", I.N(z)), h("div.ds", [locked ? I.T("Web.LevelReq", z.RequiredLevel) + " · " : "", "≤ ", UI.rarityTag(z.MaxTier)])])]));
    });
    UI.modal([h("h3", "🧭 " + I.T("Web.Zone")), g, h("div.row", h("button.btn.alt", { onclick: UI.closeModal }, I.T("Common.Close")))]);
  };
})(typeof window !== "undefined" ? window : globalThis);
