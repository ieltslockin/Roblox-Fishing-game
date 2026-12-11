// Trạng thái một ván chơi offline: dữ liệu người chơi (giống DataService.makeTemplate), túi đồ, cấp độ,
// chỉ số, sự kiện -> nhiệm vụ / hướng dẫn tân thủ. Thay cho PlayerService + QuestService + TutorialService.
// Các phần khác gắn thêm hàm vào Game.prototype: fishing.js, combat.js, town.js.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var C = G.C, F = G.F, D = G.D, U = G.util;

  G.makeTemplate = function () {
    var stats = {}, zero = {}, skills = {};
    C.StatOrder.forEach(function (s) { stats[s] = C.BaseStatValue; zero[s] = 0; });
    D.Skills.List.forEach(function (s) { skills[s.Id] = 1; });
    return {
      Version: 2,
      Level: 1, XP: 0, StatPoints: 0,
      Stats: stats, Trained: U.deepCopy(zero), Essence: U.deepCopy(zero), EssenceCount: 0,
      Training: { Day: 0, Used: 0, Sessions: 0 },
      MonthlyPassUntil: 0,
      Coins: C.StartingCoins, Pearls: C.StartingPearls,
      Inventory: U.deepCopy(C.StartingItems),
      Equipped: U.deepCopy(C.StartingEquipment),
      BrokenRods: {}, AttachedBait: "",
      Tutorial: { Started: false, Step: 1, Progress: 0, Done: false, Skipped: false },
      FishBag: [], SkillLevels: skills,
      Quests: { ChainIndex: 1, BountiesDone: 0 },
      Records: { TotalCaught: 0, TotalDefeated: 0, BestTier: 0, CoinsEarned: 0 },
      Codex: {},
      Settings: { Language: "", LanguageChosen: false },
    };
  };

  function reconcileInto(target, template) {
    Object.keys(template).forEach(function (k) {
      if (target[k] === undefined || target[k] === null) target[k] = U.deepCopy(template[k]);
      else if (typeof template[k] === "object" && !Array.isArray(template[k]) && typeof target[k] === "object") reconcileInto(target[k], template[k]);
    });
  }
  var NESTED = ["Stats", "Trained", "Essence", "SkillLevels", "Quests", "Records", "Training", "Settings", "Tutorial"];
  // Giống DataService.reconcile: bổ sung trường mới, KHÔNG tặng lại túi đồ khởi đầu
  G.reconcile = function (data) {
    var t = G.makeTemplate();
    Object.keys(t).forEach(function (k) { if (data[k] === undefined || data[k] === null) data[k] = t[k]; });
    NESTED.forEach(function (k) {
      if (data[k] && typeof data[k] === "object") reconcileInto(data[k], t[k]);
      else data[k] = t[k];
    });
    if (!Array.isArray(data.FishBag)) data.FishBag = [];
    return data;
  };

  function Game(saved, opts) {
    opts = opts || {};
    this.rng = opts.rng || Math.random;
    this.unixTime = opts.unixTime || function () { return Math.floor(Date.now() / 1000); };
    this.data = G.reconcile(saved ? U.deepCopy(saved) : G.makeTemplate());
    this.now = 0;
    this.listeners = [];
    this.rt = {
      place: "dock", zoneId: "Harbor", hp: 1, chum: null, session: null, auto: null, holding: false,
      fight: null, skillCd: {}, potionReadyAt: 0, timers: [], devPremium: false,
      gather: { outhouseReady: 0, poopReady: 0, poopUntil: 0, wheat: [0, 0, 0, 0, 0, 0] },
      recipeTimes: 1,
    };
    this.derivedCache = null;
    this.rt.hp = this.derived().MaxHP;
    this.sanitize();
  }
  G.Game = Game;
  G.newGame = function (saved, opts) { return new Game(saved, opts); };
  var P = Game.prototype;

  // ===== Sự kiện cho giao diện =====
  P.on = function (fn) { this.listeners.push(fn); };
  P.emit = function (type, payload) {
    for (var i = 0; i < this.listeners.length; i++) this.listeners[i](type, payload || {});
  };
  // Thông báo: key là khóa chuỗi Lang (vd "Server.Bought"); tham số có thể là {n: mục dữ liệu} để dịch tên
  P.notify = function (kind, key) {
    this.emit("notify", { kind: kind, key: key, args: Array.prototype.slice.call(arguments, 2) });
  };
  P.changed = function (statsChanged) {
    if (statsChanged) {
      var before = this.derivedCache;
      this.derivedCache = null;
      var d = this.derived();
      if (before) {
        var ratio = before.MaxHP > 0 ? this.rt.hp / before.MaxHP : 1;
        this.rt.hp = Math.max(1, d.MaxHP * ratio);
      }
    }
    this.dirty = true;
    this.emit("changed");
  };
  P.derived = function () {
    if (!this.derivedCache) this.derivedCache = F.derived(this.data);
    return this.derivedCache;
  };
  P.totals = function () { return F.statTotals(this.data); };
  P.random = function () { return this.rng(); };
  P.randInt = function (lo, hi) { return lo + Math.floor(this.rng() * (hi - lo + 1)); };
  P.uid = function () {
    var s = "";
    for (var i = 0; i < 4; i++) s += ("000" + Math.floor(this.rng() * 65536).toString(16)).slice(-4);
    return s;
  };
  // Hẹn giờ theo đồng hồ game (thay cho task.delay)
  P.after = function (seconds, fn) { this.rt.timers.push({ at: this.now + seconds, fn: fn }); };

  // ===== Tiền & đồ =====
  P.count = function (id) { return this.data.Inventory[id] || 0; };
  P.addItem = function (id, n) {
    if (!G.Items[id] || n <= 0) return;
    this.data.Inventory[id] = (this.data.Inventory[id] || 0) + n;
    this.changed();
  };
  P.removeItem = function (id, n) {
    var have = this.count(id);
    if (have < n) return false;
    if (have - n > 0) this.data.Inventory[id] = have - n;
    else delete this.data.Inventory[id];
    this.changed();
    return true;
  };
  P.spend = function (currency, amount) {
    if (amount < 0 || (this.data[currency] || 0) < amount) return false;
    this.data[currency] -= amount;
    this.changed();
    return true;
  };
  P.give = function (currency, amount) {
    if (amount <= 0) return;
    this.data[currency] = (this.data[currency] || 0) + Math.floor(amount);
    this.changed();
  };
  P.giveRewards = function (r) {
    if (r.Coins) this.give("Coins", r.Coins);
    if (r.Pearls) this.give("Pearls", r.Pearls);
    var self = this;
    if (r.Items) Object.keys(r.Items).forEach(function (id) { self.addItem(id, r.Items[id]); });
  };

  // ===== Cấp độ & chỉ số =====
  P.addXP = function (amount) {
    var d = this.data;
    if (amount <= 0 || d.Level >= C.MaxLevel) return;
    d.XP += Math.floor(amount);
    var leveled = false;
    while (d.Level < C.MaxLevel && d.XP >= F.xpToNext(d.Level)) {
      d.XP -= F.xpToNext(d.Level);
      d.Level += 1;
      d.StatPoints += C.StatPointsPerLevel;
      leveled = true;
      this.notify("LevelUp", "Server.LevelUp", d.Level, C.StatPointsPerLevel);
      this.emit("levelUp", { level: d.Level });
    }
    if (d.Level >= C.MaxLevel) d.XP = 0;
    if (leveled) {
      this.derivedCache = null;
      this.rt.hp = this.derived().MaxHP;
      this.fire("LevelChanged", d.Level);
    }
    this.changed(leveled);
  };
  P.allocateStat = function (stat, amount) {
    var d = this.data;
    if (!C.StatInfo[stat] || d.StatPoints <= 0) return false;
    amount = typeof amount === "number" && amount === amount ? Math.floor(amount) : 1;
    amount = U.clamp(amount, 1, d.StatPoints);
    d.StatPoints -= amount;
    d.Stats[stat] += amount;
    this.changed(true);
    this.fire("StatAllocated", stat, amount);
    return true;
  };
  P.isBusy = function () { return !!(this.rt.session || this.rt.fight); };
  P.equip = function (id) {
    var item = G.Items[id];
    if (!item || !G.isGear(item)) return false;
    if (this.count(id) <= 0) { this.notify("Error", "Server.NotOwned", { n: item }); return false; }
    if (item.Type === "Rod" && (this.isBusy() || this.rt.auto)) { this.notify("Error", "Server.CantSwapRod"); return false; }
    this.data.Equipped[item.Type] = id;
    this.notify("Success", "Server.Equipped", { n: item });
    this.changed(true);
    this.fire("ItemEquipped", id);
    return true;
  };
  P.usePotion = function () {
    var max = this.derived().MaxHP;
    if (this.now < this.rt.potionReadyAt) return false;
    if (this.rt.hp >= max) { this.notify("Info", "Server.HealthFull"); return false; }
    var missing = 1 - this.rt.hp / max;
    var order = missing > 0.4 ? ["Potion_Large", "Potion_Small"] : ["Potion_Small", "Potion_Large"];
    for (var i = 0; i < order.length; i++) {
      if (this.removeItem(order[i], 1)) {
        this.rt.hp = Math.min(max, this.rt.hp + max * G.Items[order[i]].HealPercent);
        this.rt.potionReadyAt = this.now + C.Combat.PotionCooldown;
        this.emit("potion", {});
        return true;
      }
    }
    this.notify("Error", "Server.NoPotions");
    return false;
  };
  P.isPremium = function () {
    return this.rt.devPremium || (this.data.MonthlyPassUntil || 0) > this.unixTime();
  };

  // ===== Sự kiện tiến độ (PlayerService.Events) -> nhiệm vụ + hướng dẫn =====
  P.fire = function (ev, a, b) {
    this.questEvent(ev, a, b);
    this.tutorialEvent(ev, a, b);
  };

  // --- Nhiệm vụ Bà Năm (QuestService) ---
  P.questActiveDef = function () {
    var q = this.data.Quests, a = q.Active;
    if (!a) return null;
    return a.Id === "Bounty" ? a.Def : G.QuestById[a.Id] || null;
  };
  P.questOffer = function () {
    var q = this.data.Quests;
    if (q.Active) return null;
    return D.Quests.Chain[q.ChainIndex - 1] || F.makeBounty(this.data.Level);
  };
  P.questComplete = function () {
    var def = this.questActiveDef();
    return !!def && this.data.Quests.Active.Progress >= F.targetOf(def.Objective);
  };
  P.questEvent = function (ev, a, b) {
    var def = this.questActiveDef();
    if (!def) return;
    var act = this.data.Quests.Active;
    var next = F.objectiveApply(def.Objective, act.Progress, ev, a, b);
    if (next === null || next === act.Progress) return;
    var was = this.questComplete();
    act.Progress = next;
    this.changed();
    if (!was && this.questComplete()) {
      this.notify("Quest", "Server.QuestComplete", { f: def, field: "Title" });
      this.emit("questComplete", { quest: def });
    }
  };
  P.questAccept = function () {
    if (!this.data.Tutorial.Done) { this.notify("Info", "Server.QuestNeedTutorial"); return false; }
    var offer = this.questOffer();
    if (!offer) return false;
    var q = this.data.Quests;
    q.Active = { Id: offer.Id, Progress: 0 };
    if (offer.Id === "Bounty") q.Active.Def = offer;
    if (offer.Objective.Type === "ReachLevel") q.Active.Progress = Math.min(this.data.Level, offer.Objective.Level);
    this.changed();
    this.notify("Quest", "Server.QuestAccepted", { f: offer, field: "Title" });
    return true;
  };
  P.questTurnIn = function () {
    var def = this.questActiveDef();
    if (!def) return false;
    if (!this.questComplete()) { this.notify("Error", "Server.QuestNotDone"); return false; }
    var q = this.data.Quests;
    q.Active = null;
    delete q.Active;
    if (def.Id === "Bounty") q.BountiesDone += 1;
    else q.ChainIndex += 1;
    this.giveRewards(def.Reward);
    this.changed();
    this.notify("Quest", "Server.QuestTurnedIn", { f: def, field: "Title" });
    this.emit("questTurnedIn", { quest: def });
    return true;
  };

  // --- Hướng dẫn khởi đầu (TutorialService) ---
  var VETERAN_LEVEL = 3, VETERAN_CAUGHT = 10;
  P.tutorialStep = function () {
    var t = this.data.Tutorial;
    if (!t || t.Done) return null;
    return D.Tutorial[t.Step - 1] || null;
  };
  function finishTutorial(t, skipped) {
    t.Done = true; t.Skipped = !!skipped; t.Started = true; t.Progress = 0; t.Step = D.Tutorial.length + 1;
  }
  P.tutorialAdvance = function (step) {
    var t = this.data.Tutorial;
    if (step.Reward) this.giveRewards(step.Reward);
    t.Started = true;
    t.Step += 1;
    t.Progress = 0;
    var done = t.Step > D.Tutorial.length;
    if (done) finishTutorial(t, false);
    this.changed();
    this.notify("Success", "Server.TutorialStepDone", { f: step, field: "Title" });
    if (done) this.notify("Quest", "Server.TutorialDone");
    this.emit("tutorial", { completed: step.Id, done: t.Done });
    this.tutorialSkipSatisfied();
  };
  P.tutorialSkipSatisfied = function () {
    var step = this.tutorialStep();
    if (step && step.Objective.Type === "AllocateStat" && this.data.StatPoints <= 0 && this.data.Level > 1) {
      this.tutorialAdvance(step);
    }
  };
  P.tutorialEvent = function (ev, a, b) {
    var step = this.tutorialStep();
    if (!step) return;
    var t = this.data.Tutorial;
    var next = F.objectiveApply(step.Objective, t.Progress, ev, a, b);
    if (next === null || next === t.Progress) return;
    t.Progress = next;
    if (next >= F.targetOf(step.Objective)) this.tutorialAdvance(step);
    else this.changed();
  };
  P.tutorialStart = function () {
    var t = this.data.Tutorial;
    if (!t.Done && !t.Started) { t.Started = true; this.changed(); }
  };
  P.tutorialSkip = function () {
    var t = this.data.Tutorial;
    if (t.Done) return;
    finishTutorial(t, true);
    this.changed();
    this.emit("tutorial", { done: true, skipped: true });
  };
  // Mở một chỗ trong làng (Bà Năm, tiệm, bàn chế tạo...): như ProximityPrompt "Interact"
  P.interact = function (what) { this.fire("Interacted", what); };
  P.goTo = function (place, destination) {
    if (this.rt.fight || this.rt.session) return false;
    this.rt.place = place;
    if (destination) this.fire("Teleported", destination);
    this.emit("place", { place: place });
    return true;
  };

  // Kiểm tra lại dữ liệu khi nạp (QuestService.sanitize + TutorialService.onLoaded)
  P.sanitize = function () {
    var d = this.data, q = d.Quests;
    if (q.Active && !this.questActiveDef()) delete q.Active;
    q.ChainIndex = U.clamp(Math.floor(Number(q.ChainIndex) || 1), 1, D.Quests.Chain.length + 1);
    var t = d.Tutorial;
    t.Step = U.clamp(Math.floor(Number(t.Step) || 1), 1, D.Tutorial.length + 1);
    if (t.Step > D.Tutorial.length) t.Done = true;
    if (!t.Done && !t.Started && (d.Level >= VETERAN_LEVEL || d.Records.TotalCaught >= VETERAN_CAUGHT)) finishTutorial(t, true);
    if (t.Started) this.tutorialSkipSatisfied();
    var self = this;
    Object.keys(d.Inventory).forEach(function (id) {
      var n = Math.floor(Number(d.Inventory[id]) || 0);
      if (!G.Items[id] || n <= 0) delete d.Inventory[id];
      else d.Inventory[id] = n;
    });
    d.FishBag = d.FishBag.filter(function (f) { return f && G.Fish[f.Species]; });
    G.D.Items.Slots.forEach(function (slot) {
      var id = d.Equipped[slot];
      if (id && (!G.Items[id] || G.Items[id].Type !== slot)) delete d.Equipped[slot];
    });
    self.derivedCache = null;
  };

  // ===== Vòng lặp =====
  P.update = function (dt) {
    if (!(dt > 0)) return;
    dt = Math.min(dt, 1);
    this.now += dt;
    var max = this.derived().MaxHP;
    // Roblox tự hồi 1% máu tối đa mỗi giây
    if (this.rt.hp < max) this.rt.hp = Math.min(max, this.rt.hp + max * 0.01 * dt);
    if (this.rt.hp > max) this.rt.hp = max;
    if (this.rt.timers.length) {
      var due = [], keep = [], now = this.now;
      this.rt.timers.forEach(function (t) { (t.at <= now ? due : keep).push(t); });
      this.rt.timers = keep;
      due.sort(function (a, b) { return a.at - b.at; });
      due.forEach(function (t) { t.fn(); });
    }
    if (this.updateFishing) this.updateFishing(dt);
    if (this.updateCombat) this.updateCombat(dt);
    if (this.updateTraining) this.updateTraining(dt);
  };
})(typeof window !== "undefined" ? window : globalThis);
