// Giao tranh với cá phản kháng — bản offline của CombatService.
// Cá dưới nước bắn đòn lên 3 làn (-1, 0, 1). Có báo hiệu (Windup) để né; đòn diện rộng không né được.
// Kỹ năng yếu đánh ngay; kỹ năng có cutscene: cá ngừng đánh, sát thương tính sau cutscene.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var C = G.C, F = G.F;
  var CC = C.Combat;
  var P = G.Game.prototype;
  var LANES = [-1, 0, 1];

  P.startFight = function (fish) {
    var species = G.Fish[fish.Species];
    var stats = F.fishCombatStats(fish.Level, fish.Tier);
    var der = this.derived();
    var now = this.now;
    var intro = fish.Tier >= CC.RareCutsceneTier ? CC.IntroDuration : 0;
    this.rt.fight = {
      fish: fish, species: species, stats: stats, hp: stats.MaxHP, maxHp: stats.MaxHP,
      lane: 0, lastLaneChange: -1, stunUntil: 0, buffUntil: 0,
      mana: der.MaxMana, maxMana: der.MaxMana, manaRegen: der.ManaRegen,
      pausedUntil: now + intro, intro: intro, startedAt: now,
      nextAttackAt: now + intro + 2, pending: null, casts: [],
    };
    this.emit("fightStart", { fight: this.rt.fight });
  };

  P.endFight = function (result) {
    var f = this.rt.fight;
    if (!f) return;
    this.rt.fight = null;
    var payload = { result: result, species: f.species, fish: f.fish };
    if (result === "Victory") {
      var xp = F.xpReward(f.fish.Level, this.data.Level);
      this.data.Records.TotalDefeated += 1;
      payload.entry = this.giveFish(f.fish, true);
      this.addXP(xp);
      payload.xp = xp;
    } else if (result === "Defeat") {
      this.rt.hp = this.derived().MaxHP; // hồi sinh đầy máu
    }
    this.emit("fightEnd", payload);
  };

  P.beginAttack = function (f, now) {
    var attack = F.pickAttack(f.fish.Tier, this.rng);
    var lanes = [f.lane];
    if (attack.Lanes >= 3) lanes = LANES.slice();
    else if (attack.Lanes >= 2) {
      var others = LANES.filter(function (l) { return l !== f.lane; });
      lanes.push(others[this.randInt(1, others.length) - 1]);
    }
    var windup = f.stats.Windup * attack.WindupMult;
    f.pending = { lanes: lanes, impactAt: now + windup, attack: attack, duration: windup, startedAt: now };
    this.emit("windup", { lanes: lanes, duration: windup, attack: attack, unavoidable: attack.Unavoidable === true });
  };

  P.resolveImpact = function (f, now) {
    var p = f.pending;
    f.pending = null;
    var unavoidable = p.attack.Unavoidable === true;
    var res = { hit: false, damage: 0, lanes: p.lanes, unavoidable: unavoidable, attack: p.attack };
    if (unavoidable || p.lanes.indexOf(f.lane) >= 0) {
      var dmg = F.damageTaken(f.stats.Damage * p.attack.DamageMult, this.derived());
      this.rt.hp -= dmg;
      res.hit = true;
      res.damage = dmg;
    }
    f.nextAttackAt = now + (this.random() < f.stats.DoubleStrikeChance ? 0.35 : f.stats.AttackInterval);
    this.emit("impact", res);
  };

  P.cancelPending = function (f) {
    if (f.pending) { f.pending = null; this.emit("attackCancelled", {}); }
  };

  P.updateCombat = function () {
    var f = this.rt.fight;
    if (!f) return;
    var now = this.now;
    // cutscene kỹ năng xong -> áp dụng
    if (f.casts.length) {
      var due = f.casts.filter(function (c) { return c.at <= now; });
      f.casts = f.casts.filter(function (c) { return c.at > now; });
      for (var i = 0; i < due.length && this.rt.fight === f; i++) this.applySkill(f, due[i].skill, due[i].level);
      if (this.rt.fight !== f) return;
    }
    if (this.rt.hp <= 0) { this.rt.hp = 0; this.endFight("Defeat"); return; }
    if (now - f.startedAt > CC.FightTimeout) { this.endFight("Escaped"); return; }
    f.mana = Math.min(f.maxMana, f.mana + f.manaRegen * (now - (f.lastManaTick || f.startedAt)));
    f.lastManaTick = now;
    var paused = now < f.pausedUntil, stunned = now < f.stunUntil;
    if (f.pending) {
      if (stunned || paused) {
        this.cancelPending(f);
        f.nextAttackAt = Math.max(f.stunUntil, f.pausedUntil) + 0.8;
      } else if (now >= f.pending.impactAt) {
        this.resolveImpact(f, now);
        if (this.rt.hp <= 0) { this.rt.hp = 0; this.endFight("Defeat"); }
      }
    } else if (!stunned && !paused && now >= f.nextAttackAt) {
      this.beginAttack(f, now);
    }
  };

  P.applySkill = function (f, skill, level) {
    if (this.rt.fight !== f) return;
    var der = this.derived(), now = this.now;
    var form = F.formFor(skill, level)[1];
    var out = { skill: skill, form: form };
    if (skill.Kind === "Damage" || skill.Kind === "Stun") {
      var dmg = F.skillDamage(skill, level, der, now < f.buffUntil);
      var crit = this.random() < der.CritChance;
      if (crit) dmg *= CC.CritMultiplier;
      dmg = Math.max(1, Math.floor(dmg));
      f.hp = Math.max(0, f.hp - dmg);
      out.damage = dmg;
      out.crit = crit;
      if (skill.Kind === "Stun") { f.stunUntil = now + skill.StunDuration; out.stun = skill.StunDuration; }
    } else if (skill.Kind === "Heal") {
      var max = der.MaxHP;
      var amount = Math.floor(max * skill.HealPercent * F.skillLevelMultiplier(level));
      this.rt.hp = Math.min(max, this.rt.hp + amount);
      out.heal = amount;
    } else if (skill.Kind === "Buff") {
      f.buffUntil = now + skill.Duration;
      out.buff = skill.Duration;
    }
    out.fishHp = f.hp;
    this.emit("skillHit", out);
    if (f.hp <= 0) this.endFight("Victory");
  };

  P.skillReady = function (id) { return !(this.rt.skillCd[id] && this.now < this.rt.skillCd[id] - 0.05); };

  P.useSkill = function (id) {
    var f = this.rt.fight, skill = G.Skills[id];
    if (!f || !skill) return false;
    var d = this.data;
    if (d.Level < skill.UnlockLevel) { this.notify("Error", "Server.SkillUnlockAt", { n: skill }, skill.UnlockLevel); return false; }
    var now = this.now;
    if (now < f.pausedUntil) return false;
    if (!this.skillReady(id)) return false;
    var cost = skill.ManaCost || 0;
    if (f.mana + 0.01 < cost) { this.emit("noMana", { skill: skill, cost: cost }); return false; }
    f.mana -= cost;
    var cd = F.skillCooldown(skill, this.derived());
    this.rt.skillCd[id] = now + cd;
    var level = d.SkillLevels[id] || 1;
    var cut = skill.Cutscene || 0;
    var form = F.formFor(skill, level);
    this.emit("skill", { skill: skill, form: form[1], formData: form[0], level: level, cooldown: cd, cutscene: cut });
    if (cut > 0) {
      f.pausedUntil = now + cut + CC.CutsceneBuffer;
      this.cancelPending(f);
      f.nextAttackAt = Math.max(f.nextAttackAt, f.pausedUntil + 1);
      f.casts.push({ at: now + cut, skill: skill, level: level });
    } else {
      this.applySkill(f, skill, level);
    }
    return true;
  };

  P.dodge = function (lane) {
    var f = this.rt.fight;
    if (!f || LANES.indexOf(lane) < 0) return false;
    if (this.now - f.lastLaneChange < CC.LaneSwitchCooldown) return false;
    f.lastLaneChange = this.now;
    f.lane = lane;
    this.emit("lane", { lane: lane });
    return true;
  };
  P.dodgeBy = function (delta) {
    var f = this.rt.fight;
    if (!f) return false;
    return this.dodge(Math.max(-1, Math.min(1, f.lane + delta)));
  };
  P.flee = function () { if (this.rt.fight) this.endFight("Fled"); };
})(typeof window !== "undefined" ? window : globalThis);
