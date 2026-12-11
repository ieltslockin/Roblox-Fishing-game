// Câu cá — bản offline của FishingService:
//   mồi nền (bọt nước) -> gắn mồi -> quăng phao -> cá cắn -> mini-game kéo (ReelSim) -> giỏ cá / giao tranh.
// Mặt nước 2D tính theo "stud" như Roblox: người chơi đứng ở (0, 0) trên cầu cảng, y là khoảng cách ra biển.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var C = G.C, F = G.F, U = G.util;
  var FC = C.Fishing;
  var P = G.Game.prototype;

  P.zone = function () { return G.D.Zones[this.rt.zoneId] || G.D.Zones.Harbor; };
  P.setZone = function (id) {
    var zone = G.D.Zones[id];
    if (!zone || this.isBusy() || this.rt.auto) return false;
    if (this.data.Level < zone.RequiredLevel) {
      this.notify("Error", "Server.ZoneNeedLevel", zone.RequiredLevel, { n: zone });
      return false;
    }
    if (this.rt.zoneId !== id) this.clearChum();
    this.rt.zoneId = id;
    this.emit("zone", { zone: zone });
    return true;
  };

  // ===== Bọt nước =====
  P.activeChum = function (x, y) {
    var c = this.rt.chum;
    if (!c || this.now > c.expiresAt) return null;
    var dx = x - c.x, dy = y - c.y;
    return Math.sqrt(dx * dx + dy * dy) <= FC.GroundBaitRadius ? c : null;
  };
  P.clearChum = function () { if (this.rt.chum) { this.rt.chum = null; this.emit("chum", { chum: null }); } };
  P.throwGroundBaitAt = function (item, x, y) {
    if (!this.removeItem(item.Id, 1)) return false;
    var zone = this.zone();
    this.rt.chum = { x: x, y: y, expiresAt: this.now + (item.Duration || FC.GroundBaitDuration), item: item, duration: item.Duration || FC.GroundBaitDuration };
    var r = F.catchTierRange(zone.MaxTier, item.MaxFishTier);
    var tierText = r[0] === r[1] ? { n: G.rarity(r[1]) } : { join: [{ n: G.rarity(r[0]) }, " – ", { n: G.rarity(r[1]) }] };
    this.notify("Success", "Server.GroundBaitThrown", { n: item }, tierText);
    if (item.MaxFishTier > zone.MaxTier) this.notify("Info", "Server.ZoneTierCap", { n: zone }, { n: G.rarity(zone.MaxTier) });
    this.emit("chum", { chum: this.rt.chum });
    this.fire("GroundBaitUsed");
    return true;
  };
  // Rải mồi nền phía trước (nút G)
  P.throwGroundBait = function (itemId) {
    var item = G.Items[itemId];
    if (!item || item.Type !== "GroundBait" || this.rt.fight) return false;
    if (this.count(itemId) <= 0) { this.needGroundBait(); return false; }
    return this.throwGroundBaitAt(item, 0, FC.GroundBaitThrowDistance);
  };
  P.needGroundBait = function () { this.notify("Error", "Server.NeedGroundBait"); this.emit("need", { what: "GroundBait" }); };
  P.needBait = function () { this.notify("Error", "Server.NeedBait"); this.emit("need", { what: "Bait" }); };

  // Món tốt nhất còn trong túi (ưu tiên món đã chọn). Mồi nền: không vượt quá độ hiếm tối đa của vùng.
  P.pickOwned = function (type, preferredId, zone) {
    var pref = preferredId && G.Items[preferredId];
    if (pref && pref.Type === type && this.count(preferredId) > 0) return pref;
    var best = null, fallback = null, self = this;
    (G.ItemsByType[type] || []).forEach(function (item) {
      if (self.count(item.Id) > 0) {
        fallback = fallback || item;
        if (!zone || (item.MaxFishTier || 0) <= zone.MaxTier) best = item;
      }
    });
    return best || fallback;
  };

  // ===== Gắn mồi =====
  P.attachBaitItem = function (item) {
    var d = this.data;
    if (G.Items[d.AttachedBait]) this.addItem(d.AttachedBait, 1);
    this.removeItem(item.Id, 1);
    d.AttachedBait = item.Id;
    this.changed();
    this.notify("Success", "Server.BaitAttached", { n: item });
    this.emit("baitAttached", { item: item });
    this.fire("BaitAttached", item.Id);
  };
  P.attachBait = function (id) {
    var item = G.Items[id];
    if (!item || item.Type !== "Bait") return false;
    if (this.rt.session || this.rt.auto || this.rt.fight) { this.notify("Error", "Server.CantSwapBait"); return false; }
    if (this.data.AttachedBait === id) { this.notify("Info", "Server.BaitAlreadyAttached", { n: item }); return false; }
    if (this.count(id) <= 0) { this.notify("Error", "Server.OutOfBait", { n: item }); return false; }
    this.attachBaitItem(item);
    return true;
  };

  // ===== Thả câu =====
  P.castProblem = function () {
    var d = this.data, rodId = d.Equipped.Rod, zone = this.zone();
    if (!rodId || !G.Items[rodId]) return ["Server.NoRodEquipped"];
    if (d.BrokenRods[rodId]) return ["Server.RodBroken"];
    if (d.FishBag.length >= C.FishBagCapacity) return ["Server.FishBagFull"];
    if (d.Level < zone.RequiredLevel) return ["Server.ZoneNeedLevel", zone.RequiredLevel, { n: zone }];
    return null;
  };
  P.notifyProblem = function (p) { this.notify.apply(this, ["Error"].concat(p)); };

  P.startCast = function (x, y) {
    var d = this.data;
    if (this.rt.session || this.rt.fight) return false;
    if (!d.AttachedBait || !G.Items[d.AttachedBait]) { this.notify("Error", "Server.NoBaitAttached"); return false; }
    var problem = this.castProblem();
    if (problem) { this.notifyProblem(problem); return false; }
    var chum = this.activeChum(x, y);
    var s = { state: "Waiting", zone: this.zone(), x: x, y: y, bait: d.AttachedBait, chum: chum, castAt: this.now };
    this.rt.session = s;
    this.emit("cast", { session: s, inBubbles: !!chum });
    if (!chum) {
      s.junk = true;
      s.biteAt = this.now + FC.JunkTimeMin + (FC.JunkTimeMax - FC.JunkTimeMin) * this.random();
    } else {
      var bait = G.Items[s.bait];
      s.biteAt = this.now + F.biteTime((bait.BiteSpeed || 0) + chum.item.BiteSpeed, this.rng);
    }
    return true;
  };
  // Nút "Thả câu" phía trước mặt; đang chờ cá thì thu câu
  P.cast = function () {
    var s = this.rt.session;
    if (s) { if (s.state === "Waiting") this.endSession("Cancelled"); return; }
    if (this.rt.auto || this.rt.fight) return;
    this.startCast(0, FC.CastDistance);
  };

  // Chạm vào mặt nước: tự rải mồi nền -> gắn mồi -> thả câu ở đúng chỗ chạm
  P.resolveTarget = function (x, y) {
    var dist = Math.sqrt(x * x + y * y);
    if (!(dist >= 0.01)) return { x: 0, y: FC.CastDistance };
    var k = U.clamp(dist, FC.MinCastDistance, FC.MaxCastDistance) / dist;
    return { x: x * k, y: y * k };
  };
  P.tapWater = function (x, y, groundBaitId, baitId) {
    var s = this.rt.session;
    if (s) { if (s.state === "Waiting") this.endSession("Cancelled"); return false; }
    if (this.rt.auto || this.rt.fight || this.isPooping()) return false;
    var problem = this.castProblem();
    if (problem) { this.notifyProblem(problem); return false; }
    var t = this.resolveTarget(x, y);
    var zone = this.zone();
    var self = this;
    var token = {};
    this.rt.auto = token;
    var gbDelay = Math.max(FC.AutoStepDelay, FC.GroundBaitActionTime);
    var atDelay = Math.max(FC.AutoStepDelay, FC.AttachBaitActionTime);
    var valid = function () { return self.rt.auto === token && !self.rt.session && !self.rt.fight; };
    var finish = function () { if (self.rt.auto === token) self.rt.auto = null; self.emit("auto", { step: null }); };

    var stepBait = function () {
      if (!valid()) return finish();
      if (!self.data.AttachedBait || !G.Items[self.data.AttachedBait]) {
        var bait = self.pickOwned("Bait", baitId);
        if (!bait) { self.needBait(); return finish(); }
        self.attachBaitItem(bait);
        self.emit("auto", { step: "AttachBait" });
        self.after(atDelay, stepCast);
        return;
      }
      stepCast();
    };
    var stepCast = function () {
      if (!valid()) return finish();
      finish();
      self.startCast(t.x, t.y);
    };

    if (!this.activeChum(t.x, t.y)) {
      var item = this.pickOwned("GroundBait", groundBaitId, zone);
      var chum = this.rt.chum;
      if (item) {
        this.throwGroundBaitAt(item, t.x, t.y);
        this.emit("auto", { step: "GroundBait" });
        this.after(gbDelay, stepBait);
        return true;
      } else if (chum && this.now <= chum.expiresAt && Math.sqrt(chum.x * chum.x + chum.y * chum.y) <= FC.MaxCastDistance) {
        t = { x: chum.x, y: chum.y }; // hết mồi nền nhưng bọt cũ còn trong tầm
      } else {
        this.needGroundBait();
        finish();
        return false;
      }
    }
    stepBait();
    return true;
  };

  P.endSession = function (reason, entry) {
    var s = this.rt.session;
    if (!s) return;
    this.rt.session = null;
    this.rt.holding = false;
    this.emit("fishingEnded", { reason: reason, fish: entry || null, session: s });
  };
  P.cancelFishing = function () {
    var s = this.rt.session;
    if (!s) { if (this.rt.auto) { this.rt.auto = null; this.emit("auto", { step: null }); } return; }
    if (s.state === "Waiting") this.endSession("Cancelled");
    else if (s.state === "Reeling") this.endSession("Escaped");
  };

  // Cho cá vào giỏ
  P.giveFish = function (fish, defeated) {
    var d = this.data, species = G.Fish[fish.Species];
    if (!species) return null;
    var entry = { Uid: this.uid(), Species: fish.Species, Tier: fish.Tier, Level: fish.Level, Weight: fish.Weight };
    d.FishBag.push(entry);
    d.Records.TotalCaught += 1;
    d.Records.BestTier = Math.max(d.Records.BestTier, fish.Tier);
    var isNew = d.Codex[species.Id] === undefined;
    d.Codex[species.Id] = Math.max(d.Codex[species.Id] || 0, fish.Weight);
    this.changed();
    this.emit("fishCaught", { entry: entry, defeated: !!defeated, isNew: isNew });
    this.fire("FishCaught", entry, !!defeated);
    return entry;
  };

  P.bite = function (s) {
    var d = this.data, der = this.derived();
    var bait = G.Items[s.bait], gb = s.chum.item;
    var luck = der.Luck + ((bait && bait.Luck) || 0) + gb.Luck;
    var r = F.catchTierRange(s.zone.MaxTier, gb.MaxFishTier);
    var tier = F.rollTier(luck, r[0], r[1], this.rng);
    var pool = G.FishByTier[tier];
    var species = pool[this.randInt(1, pool.length) - 1];
    var lv = F.fishLevelRange(tier);
    var weight = species.MinWeight + (species.MaxWeight - species.MinWeight) * Math.pow(this.random(), 1.6);
    s.fish = { Species: species.Id, Tier: tier, Level: this.randInt(lv[0], lv[1]), Weight: U.round(weight, 2) };
    d.AttachedBait = "";
    this.changed();
    var difficulty = F.reelDifficulty(tier, der.HookTier);
    s.state = "Reeling";
    s.seed = this.randInt(1, 2147483646);
    s.params = G.Reel.makeParams(difficulty, der.ReelPower, der.TensionResist, der.MaxStamina);
    s.reelStartAt = this.now + FC.ReelIntroDelay;
    s.reel = G.Reel.create(s.params, s.seed);
    s.acc = 0;
    s.toggles = [];
    s.lastHolding = false;
    this.rt.holding = false;
    this.emit("bite", { session: s, tier: tier, fights: F.fishFights(s.fish.Level), hookTooWeak: tier > der.HookTier });
  };

  P.reelHold = function (holding) { this.rt.holding = !!holding; };

  P.resolveReel = function (result) {
    var s = this.rt.session, d = this.data;
    if (result === "Caught") {
      if (F.fishFights(s.fish.Level)) {
        this.rt.session = null;
        this.rt.holding = false;
        this.emit("fishingEnded", { reason: "Fight", session: s });
        this.startFight(s.fish);
      } else {
        var entry = this.giveFish(s.fish, false);
        this.endSession("Caught", entry);
      }
    } else if (result === "Exhausted") {
      this.notify("Error", "Server.Exhausted");
      this.endSession("Exhausted");
    } else if (result === "Snapped") {
      var rodId = d.Equipped.Rod, rod = G.Items[rodId];
      if (rod && this.count(rodId) > 1) {
        this.removeItem(rodId, 1);
        this.notify("Info", "Server.RodSpareUsed", { n: rod }, this.count(rodId));
      } else {
        d.BrokenRods[rodId] = true;
      }
      this.changed();
      this.endSession("Snapped");
    } else {
      this.endSession("Escaped");
    }
  };

  P.updateFishing = function (dt) {
    var c = this.rt.chum;
    if (c && this.now > c.expiresAt) {
      this.rt.chum = null;
      this.notify("Info", "Server.BubblesFaded");
      this.emit("chum", { chum: null });
    }
    var s = this.rt.session;
    if (!s) return;
    if (s.state === "Waiting" && this.now >= s.biteAt) {
      if (s.junk) {
        this.addItem("Junk_Shoe", 1);
        this.notify("Error", "Server.JunkOnly");
        this.endSession("Junk");
      } else {
        this.bite(s);
      }
      return;
    }
    if (s.state === "Reeling" && this.now >= s.reelStartAt) {
      s.acc += dt;
      var DT = G.Reel.DT;
      while (s.acc >= DT && !s.reel.Result) {
        s.acc -= DT;
        if (this.rt.holding !== s.lastHolding) {
          s.lastHolding = this.rt.holding;
          s.toggles.push(s.reel.Step + 1);
        }
        G.Reel.step(s.reel, this.rt.holding);
      }
      if (s.reel.Result) this.resolveReel(s.reel.Result);
    }
  };
})(typeof window !== "undefined" ? window : globalThis);
