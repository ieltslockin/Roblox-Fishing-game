// Làng chài: tiệm Ông Tư (ShopService), bàn chế tạo & thớt mổ cá + nhà xí & ruộng lúa (CraftingService),
// nơi tập luyện (TrainingService). Bản web không có ngọc trai kiếm được trong game: ngọc chỉ có khi nạp Robux
// ở bản Roblox (bảng dev có nút thêm ngọc để thử).
(function (root) {
  "use strict";
  var G = root.TTCC;
  var C = G.C, F = G.F, U = G.util;
  var P = G.Game.prototype;
  var MAX_CRAFT_TIMES = 50;

  // ===== Tiệm Ông Tư =====
  P.buy = function (id, quantity) {
    var item = G.Items[id], d = this.data;
    if (!item) return false;
    if (item.Price === undefined || item.Price === null) {
      this.notify("Info", item.Type === "GroundBait" ? "Server.NotSoldCraft" : "Server.NotSold", { n: item });
      return false;
    }
    if (G.isGear(item)) {
      quantity = 1;
      if (this.count(id) > 0) { this.notify("Info", "Server.AlreadyOwned", { n: item }); return false; }
    } else {
      quantity = typeof quantity === "number" && quantity === quantity ? U.clamp(Math.floor(quantity), 1, 99) : 1;
    }
    var cost = item.Price * quantity;
    if (!this.spend(item.Currency, cost)) {
      this.notify("Error", "Server.NotEnoughCurrency", { t: "Server.Currency" + item.Currency }, U.formatNumber(cost));
      this.emit("needCurrency", { currency: item.Currency });
      return false;
    }
    this.addItem(id, quantity);
    if (G.isGear(item)) this.notify("Success", "Server.BoughtGear", { n: item });
    else this.notify("Success", "Server.Bought", quantity, { n: item });
    this.emit("bought", { item: item, quantity: quantity });
    this.fire("ItemBought", id, quantity);
    return true;
  };
  P.sellFish = function (target) {
    var d = this.data, mult = this.derived().SellMultiplier, total = 0, count = 0, keep = [];
    d.FishBag.forEach(function (f) {
      var sp = G.Fish[f.Species];
      if (sp && (target === "ALL" || f.Uid === target)) { total += F.fishPrice(sp, f.Weight, mult); count++; }
      else keep.push(f);
    });
    if (count === 0) { this.notify("Info", "Server.NoFishToSell"); return 0; }
    d.FishBag = keep;
    d.Records.CoinsEarned += total;
    this.give("Coins", total);
    this.notify("Coins", "Server.SoldFish", count, U.formatNumber(total));
    this.emit("sold", { count: count, total: total });
    this.fire("FishSold", count);
    this.fire("CoinsEarnedFromSales", total);
    return total;
  };
  P.sellItem = function (id, quantity) {
    var item = G.Items[id];
    if (!item || !item.SellPrice) return 0;
    var have = this.count(id);
    if (have <= 0) return 0;
    quantity = quantity === "ALL" ? have : typeof quantity === "number" ? U.clamp(Math.floor(quantity), 1, have) : 1;
    if (!this.removeItem(id, quantity)) return 0;
    var total = Math.floor(item.SellPrice * quantity * this.derived().SellMultiplier);
    this.data.Records.CoinsEarned += total;
    this.give(item.Currency || "Coins", total);
    this.notify("Coins", "Server.SoldItem", quantity, { n: item }, U.formatNumber(total));
    this.fire("CoinsEarnedFromSales", total);
    return total;
  };
  P.buyEssence = function (stat) {
    var d = this.data;
    if (!C.StatInfo[stat]) return false;
    var cap = C.EssenceMaxPerStat * C.EssenceAmount;
    if (d.Essence[stat] >= cap) { this.notify("Info", "Server.EssenceCap", { n: C.StatInfo[stat] }, cap); return false; }
    var cost = F.essenceCost(d.EssenceCount);
    if (!this.spend("Pearls", cost)) {
      this.notify("Error", "Server.EssenceNeedPearls", cost);
      this.emit("needCurrency", { currency: "Pearls" });
      return false;
    }
    d.Essence[stat] += C.EssenceAmount;
    d.EssenceCount += 1;
    this.changed(true);
    this.notify("Rare", "Server.EssenceBought", { n: C.StatInfo[stat] }, C.EssenceAmount);
    return true;
  };
  P.upgradeSkill = function (id) {
    var skill = G.Skills[id], d = this.data;
    if (!skill) return false;
    if (d.Level < skill.UnlockLevel) { this.notify("Error", "Server.SkillUnlockAt", { n: skill }, skill.UnlockLevel); return false; }
    var cur = d.SkillLevels[id] || 1;
    if (cur >= C.SkillMaxLevel) { this.notify("Info", "Server.SkillMaxed", { n: skill }); return false; }
    var cost = F.skillUpgradeCost(id, cur);
    if (!this.spend("Coins", cost)) { this.notify("Error", "Server.SkillNeedCoins", U.formatNumber(cost)); return false; }
    d.SkillLevels[id] = cur + 1;
    this.changed();
    this.notify("Success", "Server.SkillLevelUp", { n: skill }, cur + 1);
    var before = F.formFor(skill, cur)[1], after = F.formFor(skill, cur + 1)[1];
    this.emit("skillUpgraded", { skill: skill, level: cur + 1, newForm: after !== before ? after : 0 });
    this.fire("SkillUpgraded", id, cur + 1);
    return true;
  };
  P.repairRod = function () {
    var d = this.data, rodId = d.Equipped.Rod, rod = rodId && G.Items[rodId];
    if (!rod || !d.BrokenRods[rodId]) { this.notify("Info", "Server.RodNotBroken"); return false; }
    if (!this.spend("Coins", rod.RepairCost)) {
      this.notify("Error", "Server.RepairNeedCoins", U.formatNumber(rod.RepairCost), { n: rod });
      return false;
    }
    delete d.BrokenRods[rodId];
    this.changed();
    this.notify("Success", "Server.RodRepaired", { n: rod });
    return true;
  };

  // ===== Nhà xí & ruộng lúa =====
  P.isPooping = function () { return this.now < this.rt.gather.poopUntil; };
  P.outhouse = function () {
    var g = this.rt.gather, GC = C.Gathering, now = this.now, self = this;
    if (this.rt.fight) return false;
    if (this.isPooping()) { this.notify("Info", "Gather.PoopBusy"); return false; }
    if (now >= g.outhouseReady) {
      g.outhouseReady = now + GC.OuthouseCooldown;
      this.addItem("Waste", GC.OuthouseYield);
      this.notify("Success", "Gather.OuthouseGained", GC.OuthouseYield, { n: G.Items.Waste });
      this.emit("gathered", { kind: "Outhouse", amount: GC.OuthouseYield });
      this.fire("ItemGathered", "Waste", GC.OuthouseYield);
      return true;
    }
    if (now >= g.poopReady) {
      g.poopUntil = now + GC.PoopDuration;
      this.notify("Info", "Gather.PoopStart");
      this.emit("poop", { duration: GC.PoopDuration });
      this.after(GC.PoopDuration, function () {
        g.poopReady = self.now + GC.PoopCooldown;
        self.addItem("Waste", GC.PoopYield);
        self.notify("Success", "Gather.PoopDone", GC.PoopYield, { n: G.Items.Waste });
        self.emit("gathered", { kind: "Poop", amount: GC.PoopYield });
        self.fire("ItemGathered", "Waste", GC.PoopYield);
      });
      return true;
    }
    this.notify("Info", "Gather.OuthouseEmptyWait", Math.ceil(Math.min(g.outhouseReady, g.poopReady) - now));
    return false;
  };
  P.harvestWheat = function (index) {
    var g = this.rt.gather, now = this.now;
    if (this.rt.fight || index < 0 || index >= g.wheat.length) return false;
    if (now < g.wheat[index]) { this.notify("Info", "Gather.WheatWait", Math.ceil(g.wheat[index] - now)); return false; }
    var amount = C.Gathering.WheatYield;
    g.wheat[index] = now + C.Gathering.WheatRegrow;
    this.addItem("Wheat", amount);
    this.notify("Success", "Gather.WheatGained", amount, { n: G.Items.Wheat });
    this.emit("gathered", { kind: "Wheat", amount: amount, index: index });
    this.fire("ItemGathered", "Wheat", amount);
    return true;
  };

  // ===== Bàn chế tạo =====
  P.craftable = function (recipe) {
    var possible = MAX_CRAFT_TIMES, self = this;
    recipe.Inputs.forEach(function (i) { possible = Math.min(possible, Math.floor(self.count(i.ItemId) / i.Count)); });
    return possible;
  };
  P.craft = function (recipeId, times) {
    var recipe = G.Recipes[recipeId], self = this;
    if (!recipe) return false;
    times = typeof times === "number" && times === times ? Math.floor(times) : 1;
    times = U.clamp(times, 1, MAX_CRAFT_TIMES);
    var possible = Math.min(times, this.craftable(recipe));
    if (possible <= 0) {
      var missing = [];
      recipe.Inputs.forEach(function (i) {
        var have = self.count(i.ItemId);
        if (have < i.Count) missing.push({ t: "Crafting.MissingItem", a: [{ n: G.Items[i.ItemId] }, have, i.Count] });
      });
      this.notify("Error", "Crafting.Missing", { join: missing, sep: ", " });
      return false;
    }
    recipe.Inputs.forEach(function (i) { self.removeItem(i.ItemId, i.Count * possible); });
    var out = recipe.Output, total = out.Count * possible, item = G.Items[out.ItemId];
    var luck = this.derived().Luck, byQ = [0, 0, 0, 0];
    for (var n = 0; n < total; n++) byQ[item.Quality ? F.rollCraftQuality(luck, this.rng) : 1] += 1;
    var parts = [], best = out.ItemId;
    for (var q = 3; q >= 1; q--) {
      if (byQ[q] > 0) {
        var id = q > 1 ? G.qualityVariant(item.BaseId || out.ItemId, q) : out.ItemId;
        this.addItem(id, byQ[q]);
        parts.push({ join: ["+" + byQ[q] + " ", { n: G.Items[id] }] });
        if (q > 1 && best === out.ItemId) best = id;
      }
    }
    this.notify(byQ[3] > 0 ? "Rare" : "Success", "Crafting.CraftDone", { join: parts, sep: ", " });
    this.emit("crafted", { recipe: recipe, best: G.Items[best], total: total, byQuality: byQ });
    this.fire("ItemCrafted", out.ItemId, total);
    return true;
  };
  // target: "ALL" | Uid | số độ hiếm
  P.gut = function (target) {
    var d = this.data, bonus = this.derived().GutBonusChance, gained = {}, count = 0, bonusCount = 0, kept = [], self = this;
    var gutted = [];
    d.FishBag.forEach(function (f) {
      var sp = G.Fish[f.Species];
      var match = target === "ALL" || f.Uid === target || (typeof target === "number" && f.Tier === target);
      if (match && sp) {
        var mat = "Material_" + f.Tier, amount = F.gutYield(sp, f.Weight);
        if (self.random() < bonus) { amount += 1; bonusCount++; }
        gained[mat] = (gained[mat] || 0) + amount;
        count++;
        gutted.push(f);
      } else kept.push(f);
    });
    if (count === 0) return false;
    d.FishBag = kept;
    gutted.forEach(function (f) { self.fire("FishGutted", f); });
    var parts = [];
    for (var t = 1; t <= 10; t++) {
      var id = "Material_" + t;
      if (gained[id]) { this.addItem(id, gained[id]); parts.push({ join: [gained[id] + " ", { n: G.Items[id] }] }); }
    }
    this.changed();
    this.notify("Success", "Crafting.GutDone", count, { join: parts, sep: ", " }, bonusCount > 0 ? { t: "Crafting.GutBonus", a: [bonusCount] } : "");
    this.emit("gutted", { count: count, gained: gained });
    return true;
  };

  // ===== Tập luyện =====
  P.refreshDay = function () {
    var today = F.dayIndex(this.unixTime()), t = this.data.Training;
    if (t.Day !== today) { t.Day = today; t.Used = 0; }
  };
  P.dailyStatus = function () {
    this.refreshDay();
    return [this.data.Training.Used, F.trainingDailyLimit(this.isPremium())];
  };
  P.trainingStart = function (facilityId, a, b) {
    var d = this.data, fac = C.Training.Facilities[facilityId];
    if (!fac) return false;
    if (d.Training.Active) { this.notify("Error", "Training.AlreadyActive"); return false; }
    if (this.isBusy()) { this.notify("Error", "Training.BusyFishing"); return false; }
    var stats = [a, b];
    for (var i = 0; i < 2; i++) {
      if (!C.StatInfo[stats[i]]) return false;
      if ((d.Trained[stats[i]] || 0) >= C.Training.MaxPercent) { this.notify("Error", "Training.StatMaxed", { n: C.StatInfo[stats[i]] }); return false; }
    }
    if (a === b) { this.notify("Error", "Training.PickTwoDifferent"); return false; }
    var st = this.dailyStatus();
    if (st[0] >= st[1]) {
      var hours = Math.ceil(F.secondsUntilReset(this.unixTime()) / 3600);
      this.notify("Error", "Training.DailyLimit", st[0], st[1], hours);
      return false;
    }
    var cost = F.trainingCost(d.Level);
    if (!this.spend("Coins", cost)) { this.notify("Error", "Training.NotEnoughCoins", U.formatNumber(cost)); return false; }
    d.Training.Used += 1;
    d.Training.Active = { Facility: facilityId, Stats: stats, Elapsed: 0 };
    this.changed();
    this.notify("Success", "Training.Started", { n: fac }, { n: C.StatInfo[a] }, { n: C.StatInfo[b] }, Math.floor(C.Training.Duration / 60));
    return true;
  };
  P.trainingCancel = function () {
    if (!this.data.Training.Active) return false;
    delete this.data.Training.Active;
    this.changed();
    this.notify("Info", "Training.Cancelled");
    return true;
  };
  P.trainingNear = function () { return this.rt.place === "training" && !this.isBusy(); };
  P.trainingComplete = function () {
    var d = this.data, act = d.Training.Active, parts = [];
    delete d.Training.Active;
    d.Training.Sessions += 1;
    act.Stats.forEach(function (stat) {
      var before = d.Trained[stat] || 0;
      d.Trained[stat] = Math.min(C.Training.MaxPercent, before + C.Training.PercentPerSession);
      parts.push({ t: "Training.StatGain", a: [{ n: C.StatInfo[stat] }, d.Trained[stat] - before] });
    });
    this.changed(true);
    var fac = C.Training.Facilities[act.Facility];
    this.notify("LevelUp", "Training.Completed", fac ? { n: fac } : "?", { join: parts, sep: ", " });
    this.emit("trainingDone", { facility: act.Facility, stats: act.Stats });
    this.fire("TrainingCompleted", act.Facility);
  };
  P.updateTraining = function (dt) {
    var act = this.data.Training.Active;
    if (!act) return;
    if (this.trainingNear()) {
      act.Elapsed = Math.min(C.Training.Duration, act.Elapsed + dt);
      this.dirty = true;
    }
    if (act.Elapsed >= C.Training.Duration) this.trainingComplete();
  };

  // ===== Dev (chỉ để thử bản web) =====
  P.dev = function (what, arg) {
    var d = this.data;
    switch (what) {
      case "coins": this.give("Coins", arg || 100000); break;
      case "pearls": this.give("Pearls", arg || 1000); break; // bản Roblox: ngọc trai chỉ từ nạp Robux
      case "level": this.addXP(F.xpToNext(d.Level) - d.XP); break;
      case "items": var self = this; ["GroundBait_1", "GroundBait_3", "GroundBait_5", "Bait_1", "Bait_3", "Bait_5", "Potion_Large"].forEach(function (id) { self.addItem(id, 20); }); break;
      case "premium": this.rt.devPremium = !this.rt.devPremium; this.changed(); break;
      case "train": if (d.Training.Active) d.Training.Active.Elapsed = C.Training.Duration - 1; this.rt.place = "training"; break;
      case "resetDay": d.Training.Used = 0; this.changed(); break;
      case "fight": if (!this.isBusy()) { var tier = arg || 3, lv = F.fishLevelRange(tier); this.startFight({ Species: G.FishByTier[tier][0].Id, Tier: tier, Level: Math.max(6, lv[0]), Weight: G.FishByTier[tier][0].MaxWeight }); } break;
      case "heal": this.rt.hp = this.derived().MaxHP; break;
    }
    this.emit("changed");
  };
})(typeof window !== "undefined" ? window : globalThis);
