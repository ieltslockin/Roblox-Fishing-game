// Mini-game kéo cá "nhấp nhả" — bản JS của src/shared/ReelSim.luau (cùng bộ số ngẫu nhiên Park–Miller,
// cùng thứ tự phép tính nên ra kết quả giống hệt; xem golden.json).
(function (root) {
  "use strict";
  var G = root.TTCC;
  var R = (G.Reel = {});
  var MOD = 2147483647;
  R.DT = G.D.ReelSim.DT;
  R.MaxToggles = G.D.ReelSim.MaxToggles;

  function nextRandom(s) {
    s.Rng = (s.Rng * 48271) % MOD;
    return s.Rng / MOD;
  }
  R.normalizeSeed = function (seed) {
    seed = Math.floor(seed) % MOD;
    if (seed <= 0) seed = 1;
    return seed;
  };
  R.makeParams = function (tier, reelPower, tensionResist, maxStamina) {
    var resist = 1 - G.util.clamp(tensionResist || 0, 0, 0.8);
    var maxSeconds = 35;
    return {
      StaminaMax: Math.max(1, maxStamina || 100),
      StaminaDrain: 6 + tier * 1.6,
      StaminaThrashMult: 1.8,
      StaminaRegen: 10,
      ReelRate: 0.17 * (reelPower || 1),
      SlipRate: 0.04 + tier * 0.006,
      TensionRise: 0.42 * resist,
      TensionFall: 0.6,
      ThrashMin: Math.max(0.5, 1.7 - tier * 0.1),
      ThrashMax: Math.max(1.0, 2.9 - tier * 0.13),
      ThrashDuration: 0.55,
      ThrashRise: (0.9 + tier * 0.13) * resist,
      StartProgress: 0.2,
      MaxSeconds: maxSeconds,
      MaxSteps: Math.ceil(maxSeconds / R.DT),
    };
  };
  R.create = function (params, seed) {
    var s = {
      Params: params, Rng: R.normalizeSeed(seed), Step: 0, Time: 0,
      Progress: params.StartProgress, Tension: 0, Stamina: params.StaminaMax,
      ThrashLeft: 0, NextThrash: 0, Thrashing: false, Result: null,
    };
    s.NextThrash = params.ThrashMin + (params.ThrashMax - params.ThrashMin) * nextRandom(s);
    return s;
  };
  R.step = function (s, holding) {
    if (s.Result) return s.Result;
    var p = s.Params, dt = R.DT;
    s.Step += 1;
    s.Time += dt;
    if (s.ThrashLeft > 0) {
      s.ThrashLeft -= dt;
    } else {
      s.NextThrash -= dt;
      if (s.NextThrash <= 0) {
        s.ThrashLeft = p.ThrashDuration;
        s.NextThrash = p.ThrashMin + (p.ThrashMax - p.ThrashMin) * nextRandom(s);
      }
    }
    var thrashing = s.ThrashLeft > 0;
    s.Thrashing = thrashing;
    if (holding) {
      s.Progress += p.ReelRate * dt * (thrashing ? 0.4 : 1);
      s.Tension += (p.TensionRise + (thrashing ? p.ThrashRise : 0)) * dt;
      s.Stamina -= p.StaminaDrain * dt * (thrashing ? p.StaminaThrashMult : 1);
    } else {
      s.Progress -= p.SlipRate * dt * (thrashing ? 2 : 1);
      s.Tension -= p.TensionFall * dt * (thrashing ? 0.4 : 1);
      s.Stamina = Math.min(p.StaminaMax, s.Stamina + p.StaminaRegen * dt);
    }
    if (s.Tension < 0) s.Tension = 0;
    if (s.Tension >= 1) s.Result = "Snapped";
    else if (s.Progress >= 1) s.Result = "Caught";
    else if (s.Stamina <= 0) s.Result = "Exhausted";
    else if (s.Progress <= 0 || s.Step >= p.MaxSteps) s.Result = "Escaped";
    return s.Result;
  };
  R.replay = function (params, seed, toggles) {
    var s = R.create(params, seed), holding = false, ti = 0;
    while (!s.Result) {
      var next = s.Step + 1;
      while (toggles[ti] !== undefined && toggles[ti] <= next) { holding = !holding; ti++; }
      R.step(s, holding);
    }
    return [s.Result, s.Step];
  };
})(typeof window !== "undefined" ? window : globalThis);
