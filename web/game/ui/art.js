// Hình vẽ 2D: cá (theo màu / dáng trong FishData), biểu tượng vật phẩm.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var A = (G.Art = {});

  var TYPE_ICON = {
    Rod: "🎣", Hook: "🪝", Armor: "🦺", Charm: "🧿", Bait: "🪱", GroundBait: "🥣",
    Potion: "🧪", Material: "🦴", Gathered: "🌾", Junk: "👟",
  };
  var SPECIAL = { Waste: "💩", Wheat: "🌾", Potion_Large: "⚗️", Charm_1: "🐚", Charm_2: "⚓", Charm_3: "💚", Charm_4: "⭐", Armor_4: "🐉" };
  A.itemIcon = function (item) { return (item && (SPECIAL[item.Id] || TYPE_ICON[item.Type])) || "❔"; };
  A.rarityColor = function (tier) { var r = G.rarity(tier); return r ? r.Color : "#ccc"; };

  // Tỉ lệ dài / cao của thân theo dáng
  var BODY = {
    Slim: 0.34, Torpedo: 0.3, Deep: 0.55, Bottom: 0.3, Disc: 0.8, Needle: 0.18, Carp: 0.42, Round: 0.5,
    Sword: 0.26, Shark: 0.3, Whale: 0.36, Armored: 0.32, Ray: 0.9, Squid: 0.3, Puffer: 0.75, Serpent: 0.14, Dragon: 0.2,
  };

  // Vẽ cá quay đầu sang phải, tâm (x, y), dài len pixel
  A.drawFish = function (ctx, fish, x, y, len, opts) {
    opts = opts || {};
    var h = len * (BODY[fish.Body] || 0.34);
    var bodyLen = len * 0.78;
    var t = opts.time || 0;
    var wag = Math.sin(t * 8) * 0.12;
    ctx.save();
    ctx.translate(x, y);
    if (opts.flip) ctx.scale(-1, 1);
    if (opts.angle) ctx.rotate(opts.angle);
    var tier = fish.Tier || 1;
    if (opts.glow !== false && (fish.Glow || 0) > 0) {
      ctx.shadowColor = fish.Accent || A.rarityColor(tier);
      ctx.shadowBlur = len * 0.25 * fish.Glow;
    }
    // đuôi
    ctx.fillStyle = fish.Accent || fish.Color;
    ctx.beginPath();
    var tx = -bodyLen / 2 + len * 0.04;
    if (fish.Body === "Ray") {
      ctx.moveTo(tx, 0);
      ctx.lineTo(-len * 0.62, Math.sin(t * 6) * h * 0.1);
      ctx.lineWidth = Math.max(1, len * 0.02);
      ctx.strokeStyle = fish.Accent || fish.Color;
      ctx.stroke();
    } else {
      ctx.moveTo(tx, 0);
      ctx.lineTo(-len / 2, -h * 0.55 + wag * h);
      ctx.quadraticCurveTo(-len * 0.42, wag * h, -len / 2, h * 0.55 + wag * h);
      ctx.closePath();
      ctx.fill();
    }
    // vây lưng
    if (fish.Dorsal && fish.Dorsal !== "None") {
      ctx.beginPath();
      var dh = fish.Dorsal === "Sail" ? h * 1.1 : fish.Dorsal === "Shark" ? h * 0.75 : h * 0.45;
      ctx.moveTo(-bodyLen * 0.2, -h * 0.4);
      ctx.lineTo(fish.Dorsal === "Shark" ? -bodyLen * 0.02 : bodyLen * 0.05, -h * 0.4 - dh);
      ctx.lineTo(bodyLen * 0.18, -h * 0.4);
      ctx.closePath();
      ctx.fill();
    }
    // thân
    var grad = ctx.createLinearGradient(0, -h / 2, 0, h / 2);
    grad.addColorStop(0, fish.Color);
    grad.addColorStop(0.55, fish.Color);
    grad.addColorStop(1, fish.Belly || fish.Color);
    ctx.fillStyle = grad;
    ctx.beginPath();
    if (fish.Body === "Ray") {
      ctx.moveTo(bodyLen / 2, 0);
      ctx.quadraticCurveTo(0, -h * 0.9, -bodyLen / 2, 0);
      ctx.quadraticCurveTo(0, h * 0.9, bodyLen / 2, 0);
    } else {
      ctx.ellipse(0, 0, bodyLen / 2, h / 2, 0, 0, Math.PI * 2);
    }
    ctx.fill();
    ctx.shadowBlur = 0;
    // hoa văn
    ctx.save();
    ctx.clip();
    ctx.fillStyle = fish.Accent || "rgba(0,0,0,.3)";
    ctx.globalAlpha = 0.55;
    var pat = fish.Pattern;
    if (pat === "Stripe" || pat === "Bands") {
      for (var i = -2; i <= 2; i++) ctx.fillRect(i * bodyLen * 0.16 - len * 0.025, -h, len * 0.05, h * 2);
    } else if (pat === "Spots" || pat === "Stars" || pat === "Patches") {
      var r = pat === "Patches" ? h * 0.22 : h * 0.08;
      for (var k = 0; k < 9; k++) {
        ctx.beginPath();
        ctx.arc(((k * 37) % 100 / 100 - 0.5) * bodyLen * 0.8, ((k * 61) % 100 / 100 - 0.5) * h * 0.7, r, 0, Math.PI * 2);
        if (pat === "Stars") ctx.fillStyle = "#fff";
        ctx.fill();
      }
    } else if (pat === "Scales") {
      ctx.strokeStyle = fish.Accent;
      ctx.lineWidth = Math.max(1, len * 0.01);
      for (var sx = -bodyLen / 2; sx < bodyLen / 2; sx += len * 0.08) {
        for (var sy = -h / 2; sy < h / 2; sy += len * 0.07) {
          ctx.beginPath();
          ctx.arc(sx, sy, len * 0.04, 0.2, Math.PI - 0.2);
          ctx.stroke();
        }
      }
    }
    ctx.restore();
    // mắt
    var ex = bodyLen * 0.32, ey = -h * 0.12, er = Math.max(1.5, len * (fish.Features && fish.Features.BigEyes ? 0.06 : 0.04));
    ctx.fillStyle = "#fff";
    ctx.beginPath();
    ctx.arc(ex, ey, er, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = fish.EyeColor || "#111";
    if (tier >= 5) { ctx.shadowColor = fish.EyeColor; ctx.shadowBlur = er * 3; }
    ctx.beginPath();
    ctx.arc(ex + er * 0.2, ey, er * 0.6, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  };

  // Ảnh nhỏ của một loài (data URL, có bộ nhớ đệm)
  var iconCache = {};
  A.fishIcon = function (fish, size) {
    size = size || 64;
    var key = fish.Id + ":" + size;
    if (iconCache[key]) return iconCache[key];
    if (typeof document === "undefined") return "";
    var c = document.createElement("canvas");
    c.width = size * 2;
    c.height = size * 2;
    var ctx = c.getContext("2d");
    A.drawFish(ctx, fish, size, size, size * 1.7, { glow: true });
    iconCache[key] = c.toDataURL();
    return iconCache[key];
  };
})(typeof window !== "undefined" ? window : globalThis);
