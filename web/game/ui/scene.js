// Cảnh 2D trên canvas: bầu trời, biển, cầu cảng, nhân vật, bọt nước, phao, cá, giao tranh, hiệu ứng.
// Mặt nước tính theo stud như bản Roblox: người chơi ở (0, 0), y = khoảng cách ra biển (0..50).
(function (root) {
  "use strict";
  var G = root.TTCC;
  var I = G.I18n, A = G.Art;
  var S = (G.Scene = {});
  var FAR = 50;
  var canvas, ctx, game, W = 0, H = 0, dpr = 1;
  var fx = [];
  var texts = [];
  var flash = null;
  var cut = null;
  var shake = 0;

  S.init = function (c, g) {
    canvas = c;
    ctx = c.getContext("2d");
    game = g;
    S.resize();
  };
  S.setGame = function (g) { game = g; fx = []; texts = []; flash = null; cut = null; };
  S.resize = function () {
    if (!canvas) return;
    dpr = Math.min(2, root.devicePixelRatio || 1);
    var r = canvas.getBoundingClientRect();
    W = Math.max(1, r.width);
    H = Math.max(1, r.height);
    canvas.width = Math.round(W * dpr);
    canvas.height = Math.round(H * dpr);
  };

  function horizon() { return H * 0.3; }
  function base() { return { x: W / 2, y: game && game.rt.fight ? H * 0.74 : H * 0.86 }; }
  function scaleAt(d) { return 1 - 0.6 * Math.min(1, Math.max(0, d) / FAR); }
  function kx() { return Math.min(W / 100, H / 45); }
  S.toScreen = function (x, y) {
    var b = base();
    var s = scaleAt(y);
    var top = horizon() + 6;
    var py = b.y - (Math.pow(Math.min(1, y / FAR), 0.85)) * (b.y - top);
    return { x: b.x + x * kx() * s * 1.25, y: py, s: s };
  };
  S.toWater = function (px, py) {
    var b = base(), top = horizon() + 6;
    var f = (b.y - py) / (b.y - top);
    if (f <= 0.02 || py < horizon()) return null;
    var y = Math.pow(Math.min(1, f), 1 / 0.85) * FAR;
    var s = scaleAt(y);
    return { x: (px - b.x) / (kx() * s * 1.25), y: y };
  };
  S.isWater = function (px, py) {
    if (py < horizon() + 4) return false;
    var b = base();
    // cầu cảng phía dưới giữa không phải nước
    return !(py > b.y - H * 0.06 && Math.abs(px - b.x) < W * 0.09);
  };

  // ===== Hiệu ứng =====
  S.floatText = function (text, x, y, color, size) {
    texts.push({ text: text, x: x, y: y, color: color || "#fff", size: size || 26, t: 0, life: 1.3 });
  };
  S.floatAtWater = function (text, wx, wy, color, size) { var p = S.toScreen(wx, wy); S.floatText(text, p.x, p.y - 20, color, size); };
  S.floatAtPlayer = function (text, color, size) {
    var p = playerPos();
    S.floatText(text, p.x, p.y - H * 0.18, color, size);
  };
  S.flash = function (text, color, dur) { flash = { text: text, color: color || "#fff", t: 0, life: dur || 1.4 }; };
  S.cutscene = function (title, sub, dur, color, icon) { cut = { title: title, sub: sub || "", t: 0, life: dur, color: color || "#ffd34d", icon: icon || "" }; };
  S.splash = function (wx, wy, color, n) {
    var p = S.toScreen(wx, wy);
    for (var i = 0; i < (n || 14); i++) {
      fx.push({ x: p.x, y: p.y, vx: (Math.random() - 0.5) * 220 * p.s, vy: -Math.random() * 260 * p.s, t: 0, life: 0.8, color: color || "#dff6ff", r: 2 + Math.random() * 3 });
    }
  };
  S.clearCutscene = function () { cut = null; };
  S.shake = function (amount) { shake = Math.max(shake, amount || 8); };

  function playerPos() {
    var b = base();
    var f = game && game.rt.fight;
    var lane = f ? f.lane : 0;
    return { x: b.x + lane * W * 0.12, y: b.y };
  }

  // ===== Vẽ =====
  function drawSky(t) {
    var h = horizon();
    var g = ctx.createLinearGradient(0, 0, 0, h);
    var zone = game ? game.rt.zoneId : "Harbor";
    var top = zone === "Abyss" ? "#1b1646" : zone === "OpenSea" ? "#3f8fd8" : "#5ab4f0";
    var bottom = zone === "Abyss" ? "#5a3c8a" : zone === "OpenSea" ? "#bfe6ff" : "#ffe7b3";
    g.addColorStop(0, top);
    g.addColorStop(1, bottom);
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W, h + 1);
    // mặt trời / trăng
    ctx.fillStyle = zone === "Abyss" ? "rgba(230,220,255,.9)" : "rgba(255,240,180,.95)";
    ctx.beginPath();
    ctx.arc(W * 0.82, h * 0.42, Math.min(W, H) * 0.05, 0, Math.PI * 2);
    ctx.fill();
    // mây
    ctx.fillStyle = "rgba(255,255,255,.75)";
    for (var i = 0; i < 4; i++) {
      var cx = ((i * 0.29 + t * 0.006 * (i + 1)) % 1.2 - 0.1) * W, cy = h * (0.2 + 0.15 * (i % 2));
      ctx.beginPath();
      ctx.ellipse(cx, cy, W * 0.06, h * 0.06, 0, 0, Math.PI * 2);
      ctx.ellipse(cx + W * 0.04, cy + 4, W * 0.05, h * 0.05, 0, 0, Math.PI * 2);
      ctx.fill();
    }
    // làng xa xa
    if (zone === "Harbor") {
      ctx.fillStyle = "#6c8a5a";
      ctx.beginPath();
      ctx.moveTo(0, h);
      ctx.quadraticCurveTo(W * 0.12, h - H * 0.07, W * 0.3, h);
      ctx.fill();
      ctx.fillStyle = "#c0603a";
      for (var k = 0; k < 4; k++) ctx.fillRect(W * (0.03 + k * 0.05), h - H * 0.035, W * 0.03, H * 0.035);
    }
  }
  function drawSea(t) {
    var h = horizon();
    var zone = game ? game.rt.zoneId : "Harbor";
    var g = ctx.createLinearGradient(0, h, 0, H);
    if (zone === "Abyss") { g.addColorStop(0, "#2a2a6e"); g.addColorStop(1, "#090a26"); }
    else if (zone === "OpenSea") { g.addColorStop(0, "#2f7fc4"); g.addColorStop(1, "#0b3c74"); }
    else { g.addColorStop(0, "#49a7d6"); g.addColorStop(1, "#14608f"); }
    ctx.fillStyle = g;
    ctx.fillRect(0, h, W, H - h);
    ctx.strokeStyle = "rgba(255,255,255,.18)";
    ctx.lineWidth = 2;
    for (var i = 0; i < 16; i++) {
      var yy = h + ((i / 16) * (H - h));
      var off = Math.sin(t * 0.8 + i) * 20;
      ctx.beginPath();
      for (var x = -20; x < W + 20; x += 40) {
        var wy = yy + Math.sin(x * 0.03 + t * 1.5 + i) * (2 + i * 0.3);
        if (x === -20) ctx.moveTo(x + off, wy);
        else ctx.lineTo(x + off, wy);
      }
      ctx.stroke();
    }
  }
  function drawDock() {
    var b = base();
    ctx.fillStyle = "#8a5a32";
    ctx.beginPath();
    ctx.moveTo(b.x - W * 0.09, H);
    ctx.lineTo(b.x - W * 0.07, b.y - H * 0.05);
    ctx.lineTo(b.x + W * 0.07, b.y - H * 0.05);
    ctx.lineTo(b.x + W * 0.09, H);
    ctx.fill();
    ctx.strokeStyle = "#5e3a1c";
    ctx.lineWidth = 2;
    for (var i = 1; i < 5; i++) {
      var y = b.y - H * 0.05 + i * (H - b.y + H * 0.05) / 5;
      ctx.beginPath();
      ctx.moveTo(b.x - W * 0.09, y);
      ctx.lineTo(b.x + W * 0.09, y);
      ctx.stroke();
    }
    if (game && game.rt.fight) {
      // 3 làn né
      for (var l = -1; l <= 1; l++) {
        var lx = b.x + l * W * 0.12;
        ctx.fillStyle = "rgba(255,255,255,.12)";
        ctx.fillRect(lx - W * 0.05, b.y - H * 0.06, W * 0.1, H * 0.1);
      }
    }
  }
  function drawPlayer(t) {
    var p = playerPos();
    var s = Math.min(W, H) * 0.0024;
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.scale(s * 60, s * 60);
    var hurt = game && game.rt.hurtUntil && game.now < game.rt.hurtUntil;
    // thân
    ctx.fillStyle = hurt ? "#ff5a5a" : "#2f6fd1";
    ctx.fillRect(-0.18, -0.9, 0.36, 0.5);
    ctx.fillStyle = "#3b3b4f";
    ctx.fillRect(-0.18, -0.42, 0.15, 0.42);
    ctx.fillRect(0.03, -0.42, 0.15, 0.42);
    // đầu + nón lá
    ctx.fillStyle = "#f2c79b";
    ctx.beginPath();
    ctx.arc(0, -1.05, 0.16, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = "#e9d27a";
    ctx.beginPath();
    ctx.moveTo(-0.34, -1.08);
    ctx.lineTo(0, -1.42);
    ctx.lineTo(0.34, -1.08);
    ctx.closePath();
    ctx.fill();
    ctx.restore();
    return { x: p.x + s * 60 * 0.15, y: p.y - s * 60 * 0.7, s: s };
  }
  function rodTip(hand, t) {
    var s = Math.min(W, H) * 0.0024 * 60;
    var bend = game && game.rt.session && game.rt.session.state === "Reeling" ? 0.35 + (game.rt.holding ? 0.25 : 0) : 0;
    return { x: hand.x + s * (0.3 + bend * 0.2), y: hand.y - s * (1.3 - bend), hand: hand };
  }
  function drawRod(hand, tip) {
    ctx.strokeStyle = "#4a2d14";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.moveTo(hand.x, hand.y);
    ctx.quadraticCurveTo((hand.x + tip.x) / 2 + 6, (hand.y + tip.y) / 2, tip.x, tip.y);
    ctx.stroke();
  }
  function drawChum(t) {
    var c = game.rt.chum;
    if (!c) return;
    var p = S.toScreen(c.x, c.y);
    var rx = G.C.Fishing.GroundBaitRadius * kx() * p.s * 1.25;
    var ry = rx * 0.32;
    var left = Math.max(0, (c.expiresAt - game.now) / c.duration);
    ctx.save();
    ctx.globalAlpha = 0.35 + 0.35 * Math.min(1, left * 4);
    ctx.fillStyle = "rgba(220,250,255,.25)";
    ctx.strokeStyle = "rgba(255,255,255,.7)";
    ctx.lineWidth = 2;
    ctx.setLineDash([6, 6]);
    ctx.beginPath();
    ctx.ellipse(p.x, p.y, rx, ry, 0, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.setLineDash([]);
    ctx.fillStyle = "rgba(255,255,255,.85)";
    for (var i = 0; i < 14; i++) {
      var a = i * 2.39996 + t * 0.3;
      var rr = ((i * 37) % 100) / 100;
      var bx = p.x + Math.cos(a) * rx * rr, by = p.y + Math.sin(a) * ry * rr - ((t * 20 + i * 7) % 12);
      ctx.beginPath();
      ctx.arc(bx, by, 2 + (i % 3), 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.restore();
    // vòng đồng hồ
    ctx.strokeStyle = "#ffffff";
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(p.x, p.y - ry - 16, 10, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * left);
    ctx.stroke();
  }
  function drawLineAndBobber(tip, t) {
    var s = game.rt.session;
    if (!s) return;
    var p = S.toScreen(s.x, s.y);
    var dip = 0;
    if (s.state === "Reeling") dip = 6 + Math.sin(t * 25) * 4;
    else dip = Math.sin(t * 3) * 2;
    ctx.strokeStyle = s.state === "Reeling" && s.reel && s.reel.Tension > 0.75 ? "#ff4d4d" : "rgba(255,255,255,.85)";
    ctx.lineWidth = 1.5;
    ctx.beginPath();
    ctx.moveTo(tip.x, tip.y);
    ctx.quadraticCurveTo((tip.x + p.x) / 2, Math.max(tip.y, p.y) + 30 * (s.state === "Reeling" && game.rt.holding ? 0 : 1), p.x, p.y + dip);
    ctx.stroke();
    var r = Math.max(4, 9 * p.s);
    ctx.fillStyle = "#ff3b30";
    ctx.beginPath();
    ctx.arc(p.x, p.y + dip - r * 0.4, r, Math.PI, 0);
    ctx.fill();
    ctx.fillStyle = "#fff";
    ctx.beginPath();
    ctx.arc(p.x, p.y + dip - r * 0.4, r, 0, Math.PI);
    ctx.fill();
    if (s.state === "Reeling") {
      ctx.strokeStyle = "rgba(255,255,255,.6)";
      ctx.beginPath();
      ctx.ellipse(p.x, p.y + dip, r * 2 + (t * 40) % 20, r * 0.7 + ((t * 40) % 20) * 0.3, 0, 0, Math.PI * 2);
      ctx.stroke();
      if (s.fish) {
        var sp = G.Fish[s.fish.Species];
        ctx.globalAlpha = 0.45;
        A.drawFish(ctx, sp, p.x + Math.sin(t * 3) * 20, p.y + 26 * p.s + 10, 90 * p.s, { time: t, flip: Math.cos(t * 3) < 0, glow: false });
        ctx.globalAlpha = 1;
      }
    }
  }
  function drawFight(t) {
    var f = game.rt.fight;
    if (!f) return;
    var p = S.toScreen(0, 13);
    p.y = H * 0.47;
    var len = Math.min(W * 0.26, H * 0.32, (70 + f.species.Length * 16) * p.s * 1.4);
    var bob = Math.sin(t * 2) * 8;
    var hurt = f.hurtUntil && game.now < f.hurtUntil;
    // vòng sáng theo độ hiếm
    var col = A.rarityColor(f.fish.Tier);
    var g = ctx.createRadialGradient(p.x, p.y + bob, len * 0.1, p.x, p.y + bob, len * 0.8);
    g.addColorStop(0, col + "88");
    g.addColorStop(1, "rgba(0,0,0,0)");
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.ellipse(p.x, p.y + bob, len * 0.8, len * 0.4, 0, 0, Math.PI * 2);
    ctx.fill();
    if (hurt) ctx.globalAlpha = 0.6 + 0.4 * Math.sin(t * 60);
    A.drawFish(ctx, f.species, p.x, p.y + bob, len, { time: t, flip: true, angle: Math.sin(t * 1.3) * 0.08 });
    ctx.globalAlpha = 1;
    if (game.now < f.stunUntil) S.drawText("💫", p.x, p.y - len * 0.3, 34);
    if (game.now < f.buffUntil) {
      var pp = playerPos();
      ctx.strokeStyle = "rgba(255,80,40,.7)";
      ctx.lineWidth = 6;
      ctx.beginPath();
      ctx.arc(pp.x, pp.y - H * 0.07, H * 0.1 + Math.sin(t * 10) * 3, 0, Math.PI * 2);
      ctx.stroke();
    }
    f._screen = { x: p.x, y: p.y, len: len };
  }
  function drawFightOverlay() {
    var f = game.rt.fight;
    if (!f || !f._screen) return;
    var p = f._screen, len = p.len;
    // báo hiệu đòn (vẽ sau cầu cảng để không bị che)
    var pend = f.pending;
    if (pend) {
      var b = base();
      var k = Math.min(1, (game.now - pend.startedAt) / pend.duration);
      var top = p.y + len * 0.2, bottom = b.y + H * 0.05;
      pend.lanes.forEach(function (l) {
        var lx = b.x + l * W * 0.12, lw = W * 0.1;
        var col = pend.attack.Unavoidable ? "160,60,255" : "255,40,40";
        var gr = ctx.createLinearGradient(0, top, 0, bottom);
        gr.addColorStop(0, "rgba(" + col + ",0)");
        gr.addColorStop(1, "rgba(" + col + "," + (0.35 + 0.45 * k) + ")");
        ctx.fillStyle = gr;
        ctx.fillRect(lx - lw / 2, top, lw, bottom - top);
        ctx.strokeStyle = "rgba(255,255,255,.9)";
        ctx.lineWidth = 3;
        ctx.strokeRect(lx - lw / 2, bottom - H * 0.12, lw, H * 0.12);
        ctx.fillStyle = "rgba(255,255,255,.85)";
        ctx.fillRect(lx - lw / 2, bottom - 6, lw * k, 6);
        S.drawText(pend.attack.Unavoidable ? "☠" : "⚠", lx, bottom - H * 0.17, Math.min(W, H) * 0.07, "#fff");
      });
    }
    if (f.beam && game.now < f.beam.until) {
      var bb = base();
      ctx.strokeStyle = f.beam.color;
      ctx.lineWidth = 10;
      ctx.globalAlpha = (f.beam.until - game.now) / 0.35;
      f.beam.lanes.forEach(function (l) {
        ctx.beginPath();
        ctx.moveTo(p.x, p.y);
        ctx.lineTo(bb.x + l * W * 0.12, bb.y - H * 0.03);
        ctx.stroke();
      });
      ctx.globalAlpha = 1;
    }
  }
  S.drawText = function (text, x, y, size, color, stroke) {
    ctx.font = "800 " + size + "px system-ui, 'Segoe UI', sans-serif";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    if (stroke !== false) {
      ctx.lineWidth = Math.max(3, size / 7);
      ctx.strokeStyle = "rgba(0,0,0,.65)";
      ctx.strokeText(text, x, y);
    }
    ctx.fillStyle = color || "#fff";
    ctx.fillText(text, x, y);
  };
  function drawEffects(dt) {
    fx = fx.filter(function (p) {
      p.t += dt;
      p.vy += 500 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      ctx.globalAlpha = Math.max(0, 1 - p.t / p.life);
      ctx.fillStyle = p.color;
      ctx.beginPath();
      ctx.arc(p.x, p.y, p.r, 0, Math.PI * 2);
      ctx.fill();
      return p.t < p.life;
    });
    ctx.globalAlpha = 1;
    texts = texts.filter(function (x) {
      x.t += dt;
      var k = x.t / x.life;
      ctx.globalAlpha = Math.max(0, 1 - k * k);
      S.drawText(x.text, x.x, x.y - k * 50, x.size * (k < 0.15 ? 0.7 + k * 2 : 1), x.color);
      return x.t < x.life;
    });
    ctx.globalAlpha = 1;
    if (flash) {
      flash.t += dt;
      var k2 = flash.t / flash.life;
      ctx.globalAlpha = Math.max(0, Math.min(1, (1 - k2) * 2));
      S.drawText(flash.text, W / 2, H * 0.32, Math.min(W, H) * 0.11 * (k2 < 0.1 ? 0.6 + k2 * 4 : 1), flash.color);
      ctx.globalAlpha = 1;
      if (flash.t > flash.life) flash = null;
    }
    if (cut) {
      cut.t += dt;
      var a = Math.min(1, cut.t * 4, (cut.life - cut.t) * 4);
      ctx.fillStyle = "rgba(0,0,0," + 0.55 * Math.max(0, a) + ")";
      ctx.fillRect(0, 0, W, H);
      ctx.fillRect(0, 0, W, H * 0.1 * a);
      ctx.fillRect(0, H - H * 0.1 * a, W, H * 0.1 * a);
      ctx.globalAlpha = Math.max(0, a);
      if (cut.icon) S.drawText(cut.icon, W / 2, H * 0.36, Math.min(W, H) * 0.18 * (1 + 0.08 * Math.sin(cut.t * 8)), "#fff", false);
      S.drawText(cut.title, W / 2, H * 0.58, Math.min(W, H) * 0.075, cut.color);
      if (cut.sub) S.drawText(cut.sub, W / 2, H * 0.68, Math.min(W, H) * 0.035, "#fff");
      ctx.globalAlpha = 1;
      if (cut.t > cut.life) cut = null;
    }
  }

  var last = 0;
  S.render = function (time) {
    if (!ctx || !game) return;
    var t = time / 1000;
    var dt = last ? Math.min(0.1, t - last) : 0;
    last = t;
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    if (shake > 0) {
      ctx.translate((Math.random() - 0.5) * shake, (Math.random() - 0.5) * shake);
      shake = Math.max(0, shake - dt * 40);
    }
    drawSky(t);
    drawSea(t);
    drawChum(t);
    drawFight(t);
    drawDock();
    drawFightOverlay();
    var hand = drawPlayer(t);
    if (!game.rt.fight) {
      var tip = rodTip(hand, t);
      drawRod(hand, tip);
      drawLineAndBobber(tip, t);
    } else {
      drawRod(hand, { x: hand.x + 20, y: hand.y - 50 });
    }
    drawEffects(dt);
  };
})(typeof window !== "undefined" ? window : globalThis);
