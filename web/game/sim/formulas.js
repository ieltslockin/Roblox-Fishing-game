// Công thức thuần — bản JS của src/shared/Formulas.luau (và vài hàm nhỏ của SkillData, FishAttackData,
// QuestData, Objectives). web/tests/check.js so từng hàm với web/tests/golden.json do Luau tính ra.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var C = G.C;
  var F = (G.F = {});
  var clamp = G.util.clamp;

  F.statBreakdown = function (data) {
    var gear = {};
    C.StatOrder.forEach(function (s) { gear[s] = 0; });
    G.D.Items.Slots.forEach(function (slot) {
      var id = data.Equipped && data.Equipped[slot];
      var item = id && G.Items[id];
      if (item && item.Stats) {
        Object.keys(item.Stats).forEach(function (stat) {
          if (gear[stat] !== undefined) gear[stat] += item.Stats[stat];
        });
      }
    });
    var out = {};
    C.StatOrder.forEach(function (stat) {
      var base = (data.Stats && data.Stats[stat]) || 0;
      var essence = (data.Essence && data.Essence[stat]) || 0;
      var percent = (data.Trained && data.Trained[stat]) || 0;
      var flat = base + essence + gear[stat];
      out[stat] = {
        Base: base, Essence: essence, Gear: gear[stat], Percent: percent, Flat: flat,
        Total: Math.floor(flat * (1 + percent / 100)),
      };
    });
    return out;
  };

  F.statTotals = function (data) {
    var b = F.statBreakdown(data), t = {};
    Object.keys(b).forEach(function (k) { t[k] = b[k].Total; });
    return t;
  };

  F.derived = function (data, totals) {
    totals = totals || F.statTotals(data);
    var d = C.Derived;
    var eq = data.Equipped || {};
    var rod = G.Items[eq.Rod || ""];
    var hook = G.Items[eq.Hook || ""];
    var armor = G.Items[eq.Armor || ""];
    var level = data.Level || 1;
    var defense = (armor && armor.Defense) || 0;
    return {
      MaxHP: Math.floor(d.HpBase + level * d.HpPerLevel + totals.VIT * d.HpPerVIT + ((armor && armor.HP) || 0)),
      ATK: Math.floor(d.AtkBase + level * d.AtkPerLevel + totals.STR * d.AtkPerSTR + ((rod && rod.ATK) || 0)),
      MaxStamina: Math.floor(d.StaminaBase + totals.END * d.StaminaPerEND),
      MaxMana: Math.floor(d.ManaBase + totals.INT * d.ManaPerINT),
      ManaRegen: d.ManaRegenBase + totals.INT * d.ManaRegenPerINT,
      Luck: totals.LUK,
      SellMultiplier: 1 + (d.SellBonusMax * totals.CHA) / (totals.CHA + d.SellBonusScale),
      GutBonusChance: totals.CHA / (totals.CHA + d.GutBonusScale),
      Defense: defense,
      DamageReduction: defense / (defense + d.ArmorScale),
      CritChance: d.CritChance,
      ReelPower: (rod && rod.ReelPower) || 1,
      TensionResist: ((rod && rod.TensionResist) || 0) + ((hook && hook.TensionResist) || 0),
      RodTier: (rod && rod.Tier) || 1,
      HookTier: (hook && hook.Tier) || 1,
    };
  };

  var B = C.Balance;
  F.xpToNext = function (level) { return Math.floor(B.XpBase * Math.pow(level, B.XpExponent)); };
  F.xpReward = function (fishLevel, playerLevel) {
    var base = B.FishXpBase * Math.pow(fishLevel, B.FishXpExponent);
    var diff = playerLevel - fishLevel;
    var start = C.Combat.LowLevelXpPenaltyStart;
    if (diff > start) {
      base *= Math.max(C.Combat.LowLevelXpPenaltyFloor, 1 - (diff - start) * C.Combat.LowLevelXpPenaltyPerLevel);
    }
    return Math.max(1, Math.floor(base));
  };
  F.fishLevelRange = function (tier) { var r = B.TierLevels[tier - 1]; return [r[0], r[1]]; };
  F.fishFights = function (level) { return level >= C.Fishing.FightLevelThreshold; };
  F.fishCombatStats = function (level, tier) {
    return {
      MaxHP: Math.floor(B.FishHpBase * Math.pow(level, B.FishHpExponent)),
      Damage: Math.floor(B.FishDamageBase + level * B.FishDamagePerLevel),
      AttackInterval: Math.max(1.4, 3.2 - tier * 0.16),
      Windup: Math.max(0.55, 1.25 - tier * 0.06),
      DoubleStrikeChance: tier >= 4 ? Math.min(0.5, (tier - 3) * 0.07) : 0,
    };
  };
  F.tierWeights = function (luck, minTier, maxTier) {
    var factor = 1 + Math.max(0, luck) / 120;
    var out = [];
    for (var t = minTier; t <= maxTier; t++) {
      out.push({ Tier: t, Weight: G.rarity(t).Weight * Math.pow(factor, (t - 1) * 0.6) });
    }
    return out;
  };
  F.catchTierRange = function (zoneMaxTier, groundBaitTier) {
    var maxTier = Math.min(zoneMaxTier, groundBaitTier);
    var minTier = Math.max(1, Math.min(maxTier, groundBaitTier - C.Fishing.GroundBaitTierWindow));
    return [minTier, maxTier];
  };
  F.rollTier = function (luck, minTier, maxTier, rng) {
    var w = F.tierWeights(luck, minTier, maxTier);
    var total = 0;
    w.forEach(function (e) { total += e.Weight; });
    var roll = rng() * total;
    for (var i = 0; i < w.length; i++) {
      roll -= w[i].Weight;
      if (roll <= 0) return w[i].Tier;
    }
    return w[w.length - 1].Tier;
  };
  F.fishPrice = function (species, weight, sellMultiplier) {
    var rarity = G.rarity(species.Tier);
    var avg = (species.MinWeight + species.MaxWeight) / 2;
    var wf = 0.6 + 0.4 * (weight / avg);
    return Math.max(1, Math.floor(species.BasePrice * rarity.PriceMult * wf * (sellMultiplier || 1)));
  };
  F.gutYield = function (species, weight) {
    return weight >= (species.MinWeight + species.MaxWeight) / 2 ? 2 : 1;
  };
  F.craftQualityChances = function (luck) {
    var c = C.Crafting;
    luck = Math.max(0, luck);
    return [
      c.FineBase + (c.FineBonus * luck) / (luck + c.FineScale),
      c.PerfectBase + (c.PerfectBonus * luck) / (luck + c.PerfectScale),
    ];
  };
  F.rollCraftQuality = function (luck, rng) {
    var q = F.craftQualityChances(luck), roll = rng();
    if (roll < q[1]) return 3;
    if (roll < q[1] + q[0]) return 2;
    return 1;
  };
  F.reelDifficulty = function (fishTier, hookTier) {
    return fishTier + Math.max(0, fishTier - hookTier) * C.Fishing.HookOvertierPenalty;
  };
  F.biteTime = function (biteSpeed, rng) {
    var f = C.Fishing;
    var base = f.BiteTimeMin + (f.BiteTimeMax - f.BiteTimeMin) * rng();
    return base * (1 - clamp(biteSpeed, 0, f.MaxBiteSpeed));
  };
  F.trainingCost = function (level) {
    return Math.floor(C.Training.CostBase * Math.pow(Math.max(1, level), C.Training.CostExponent));
  };
  F.dayIndex = function (unix) { return Math.floor((unix + C.Training.ResetUtcOffsetHours * 3600) / 86400); };
  F.trainingDailyLimit = function (premium) { return premium ? C.Training.DailyPremium : C.Training.DailyFree; };
  F.secondsUntilReset = function (unix) {
    var shifted = unix + C.Training.ResetUtcOffsetHours * 3600;
    return 86400 - (((shifted % 86400) + 86400) % 86400);
  };
  F.essenceCost = function (n) { return C.EssenceBaseCost + C.EssenceCostStep * n; };
  F.skillUpgradeCost = function (skillId, level) {
    return Math.floor(G.Skills[skillId].UpgradeBaseCost * Math.pow(level, C.SkillUpgradeCostExponent));
  };
  F.skillLevelMultiplier = function (lvl) { return 1 + (Math.max(1, lvl) - 1) * C.SkillBonusPerLevel; };
  F.skillDamage = function (skill, lvl, derived, buff) {
    var dmg = derived.ATK * (skill.Multiplier || 1) * F.skillLevelMultiplier(lvl);
    if (buff) dmg *= 1 + G.Skills.SeaFury.DamageBonus;
    return dmg;
  };
  F.skillCooldown = function (skill) { return skill.Cooldown; };
  F.damageTaken = function (raw, derived) {
    return Math.max(1, Math.floor(raw * (1 - derived.DamageReduction)));
  };

  // SkillData.formFor: [thức, số thứ tự]
  F.formFor = function (skill, lvl) {
    var forms = skill && skill.Forms;
    if (!forms) return [null, 1];
    var index = 1;
    G.D.Skills.FormUnlock.forEach(function (unlock, i) {
      if ((lvl || 1) >= unlock && forms[i]) index = i + 1;
    });
    return [forms[index - 1], index];
  };

  // FishAttackData.pick
  F.pickAttack = function (tier, rng) {
    var avail = [], total = 0;
    G.D.FishAttacks.forEach(function (a) {
      if (tier >= a.MinTier) { avail.push(a); total += a.Weight; }
    });
    var roll = rng() * total;
    for (var i = 0; i < avail.length; i++) {
      roll -= avail[i].Weight;
      if (roll <= 0) return avail[i];
    }
    return avail[avail.length - 1];
  };

  // QuestData.makeBounty (chữ giống hệt bản Luau)
  F.makeBounty = function (level) {
    var minLevel = Math.max(6, level - 3);
    return {
      Id: "Bounty", Chapter: "Bounty",
      Title: "Truy Nã Cá Dữ", TitleEn: "Wanted: Fierce Fish",
      Desc: "Hạ gục 3 con cá từ cấp " + minLevel + " trở lên.",
      DescEn: "Defeat 3 fish of level " + minLevel + " or higher.",
      Objective: { Type: "DefeatFish", Count: 3, MinLevel: minLevel },
      Reward: { Coins: Math.floor(50 * Math.pow(level, 1.8)) },
    };
  };

  // Objectives
  F.targetOf = function (o) { return o.Type === "ReachLevel" ? o.Level : o.Count || 1; };
  function typeMatches(o, itemId) {
    if (o.ItemId && o.ItemId !== itemId) return false;
    if (o.ItemType) { var it = G.Items[itemId]; return !!it && it.Type === o.ItemType; }
    return true;
  }
  // [số lượng, tuyệt đối?] hoặc null
  F.objectiveProgress = function (o, ev, a, b) {
    var k = o.Type;
    switch (ev) {
      case "FishCaught":
        if (k === "CatchFish" && a.Tier >= (o.MinTier || 1)) return [1];
        if (k === "DefeatFish" && b && a.Tier >= (o.MinTier || 1) && a.Level >= (o.MinLevel || 0)) return [1];
        break;
      case "ItemGathered": if (k === "Gather" && o.ItemId === a) return [b]; break;
      case "ItemCrafted": if (k === "Craft" && typeMatches(o, a)) return [b]; break;
      case "FishGutted": if (k === "GutFish" && a.Tier >= (o.MinTier || 1)) return [1]; break;
      case "TrainingCompleted": if (k === "Train") return [1]; break;
      case "GroundBaitUsed": if (k === "UseGroundBait") return [1]; break;
      case "CoinsEarnedFromSales": if (k === "EarnCoins") return [a]; break;
      case "LevelChanged": if (k === "ReachLevel") return [a, true]; break;
      case "BaitAttached": if (k === "AttachBait") return [1]; break;
      case "FishSold": if (k === "SellFish") return [a]; break;
      case "ItemBought": if (k === "Buy" && typeMatches(o, a)) return [b || 1]; break;
      case "ItemEquipped": if (k === "Equip" && typeMatches(o, a)) return [1]; break;
      case "SkillUpgraded": if (k === "UpgradeSkill") return [1]; break;
      case "StatAllocated": if (k === "AllocateStat") return [b || 1]; break;
      case "Teleported": if (k === "Teleport" && (o.Destination == null || o.Destination === a)) return [1]; break;
      case "Interacted": if (k === "Interact" && o.Interaction === a) return [1]; break;
    }
    return null;
  };
  F.objectiveApply = function (o, current, ev, a, b) {
    var p = F.objectiveProgress(o, ev, a, b);
    if (!p) return null;
    var next = p[1] ? p[0] : current + p[0];
    return Math.min(F.targetOf(o), next);
  };
})(typeof window !== "undefined" ? window : globalThis);
