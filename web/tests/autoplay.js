// Chơi tự động không giao diện bằng phần mô phỏng (dùng trong check.js).
// Một "bot" đơn giản: làm hướng dẫn, câu cá (giữ / thả khi cá giãy), né đòn, dùng kỹ năng, bán cá,
// thu phân, gặt lúa, chế mồi nền, cộng điểm, mua đồ, nhận / trả nhiệm vụ, tập luyện.
"use strict";

module.exports = function autoplay(G, ok, ctx) {
  const C = G.C;
  let unix = 1765400000;
  const g = G.newGame(null, { rng: G.makeRng(20261211), unixTime: () => unix });
  const counts = {};
  let errors = 0;
  g.on((type, p) => {
    counts[type] = (counts[type] || 0) + 1;
    if (type === "notify") {
      // mọi khóa thông báo phải có trong Lang (trừ khóa chỉ có ở bản web)
      if (!G.D.Lang.vi[p.key]) {
        errors++;
        if (errors < 5) console.log("  thiếu chuỗi: " + p.key);
      }
    }
  });

  const DT = 0.1;
  function tick(seconds) {
    for (let t = 0; t < seconds; t += DT) {
      // Bot kéo cá: giữ khi an toàn, thả khi cá giãy / dây căng / sắp hết sức
      const s = g.rt.session;
      if (s && s.state === "Reeling" && s.reel) {
        const r = s.reel;
        const hold = !r.Thrashing && r.Tension < 0.55 && r.Stamina > r.Params.StaminaMax * 0.25;
        g.reelHold(hold);
      }
      // Bot giao tranh: né khỏi làn bị đánh, đánh bằng kỹ năng tốt nhất có thể
      const f = g.rt.fight;
      if (f) {
        if (f.pending && !f.pending.attack.Unavoidable && f.pending.lanes.indexOf(f.lane) >= 0) {
          const safe = [-1, 0, 1].find((l) => f.pending.lanes.indexOf(l) < 0);
          if (safe !== undefined) g.dodge(safe);
        }
        if (g.rt.hp < g.derived().MaxHP * 0.35) g.usePotion();
        const skills = G.D.Skills.List.slice().reverse();
        for (const sk of skills) {
          if (g.data.Level >= sk.UnlockLevel && g.skillReady(sk.Id) && f.mana >= (sk.ManaCost || 0)) {
            if (sk.Kind === "Heal" && g.rt.hp > g.derived().MaxHP * 0.6) continue;
            if (g.useSkill(sk.Id)) break;
          }
        }
      }
      g.update(DT);
      check();
    }
  }
  function check() {
    const d = g.data;
    for (const id in d.Inventory) {
      if (!(d.Inventory[id] > 0)) {
        ok(false, "túi đồ có số lượng không hợp lệ: " + id + " = " + d.Inventory[id]);
        d.Inventory[id] = 1;
      }
    }
    if (d.FishBag.length > C.FishBagCapacity) ok(false, "giỏ cá vượt sức chứa");
    if (!(g.rt.hp >= 0 && g.rt.hp <= g.derived().MaxHP + 1e-6)) ok(false, "máu ngoài khoảng: " + g.rt.hp);
    if (d.Coins < 0 || d.Pearls < 0) ok(false, "tiền âm");
  }
  function idle() {
    let n = 0;
    while ((g.rt.session || g.rt.fight || g.rt.auto || g.isPooping()) && n++ < 3000) tick(0.5);
  }

  function ensureGroundBait() {
    const has = (G.ItemsByType.GroundBait || []).some((i) => g.count(i.Id) > 0);
    if (has) return;
    // tự làm mồi nền cấp 1 từ phân + lúa
    for (let k = 0; k < 6 && (g.count("Waste") < 2 || g.count("Wheat") < 2); k++) {
      g.outhouse();
      for (let w = 0; w < 6; w++) g.harvestWheat(w);
      tick(8);
    }
    g.craft("GroundBait_1", 5);
  }

  g.tutorialStart();
  let actions = 0;
  let bagTurns = 0;
  const startCoins = g.data.Coins;
  for (let round = 0; round < 400; round++) {
    actions++;
    idle();
    const d = g.data;
    // Cộng điểm
    if (d.StatPoints > 0) g.allocateStat(["STR", "VIT", "END"][round % 3], d.StatPoints);
    // Bán / mổ khi giỏ đầy dần
    if (d.FishBag.length >= 12) {
      if (bagTurns++ % 3 === 1) g.gut("ALL");
      else g.sellFish("ALL");
    }
    // Mồi
    ensureGroundBait();
    if (g.count("Bait_1") + g.count("Bait_2") + g.count("Bait_3") < 3 && !d.AttachedBait) {
      if (!g.buy("Bait_1", 20)) g.craft("Bait_1", 2);
    }
    if (g.count("Material_1") >= 2 && g.count("Wheat") >= 2) g.craft("GroundBait_2", 1);
    // Cần gãy
    if (d.BrokenRods[d.Equipped.Rod]) g.repairRod();
    // Mua đồ & nâng kỹ năng khi có tiền
    // (chỉ mua cần / móc khi nhiệm vụ yêu cầu: mua trước khi nhận nhiệm vụ "Buy" thì không mua lại được)
    const active = d.Quests.Active && d.Quests.Active.Id;
    if (active === "N02" && !g.count("Rod_2")) { g.buy("Rod_2"); g.equip("Rod_2"); }
    if (active === "N03" && !g.count("Hook_2")) { g.buy("Hook_2"); g.equip("Hook_2"); }
    if (d.Coins > 800 && (active !== "N02" || g.count("Rod_2"))) g.upgradeSkill("RodStrike");
    if (g.count("Potion_Small") < 2 && d.Coins > 200) g.buy("Potion_Small", 3);
    // Hướng dẫn & nhiệm vụ
    const step = g.tutorialStep();
    if (step && step.Objective.Type === "Interact") g.interact("Quest");
    if (step && step.Objective.Type === "Gather") { g.outhouse(); g.harvestWheat(round % 6); tick(1); }
    if (d.Tutorial.Done) {
      if (g.questComplete()) g.questTurnIn();
      if (!d.Quests.Active) g.questAccept();
    }
    // Tập luyện thỉnh thoảng
    if (round === 150) {
      if (d.Coins < G.F.trainingCost(d.Level)) g.dev("coins", G.F.trainingCost(d.Level)); // nút dev của bản web
      if (g.trainingStart("Gym", "STR", "VIT")) {
        g.goTo("training");
        tick(C.Training.Duration + 2);
        g.goTo("dock");
      }
    }
    if (round === 300) unix += 86400; // sang ngày mới
    // Câu
    const x = ((round * 7) % 30) - 15;
    g.tapWater(x, 24);
    tick(30);
  }
  idle();

  // Lưu / nạp / checksum
  const packed = G.Save.pack(g.data);
  const back = G.Save.unpack(JSON.stringify(packed));
  ok(back.ok && JSON.stringify(back.data) === JSON.stringify(g.data), "lưu rồi nạp lại phải ra đúng dữ liệu");
  const tampered = JSON.parse(JSON.stringify(packed));
  tampered.data = tampered.data.replace('"Coins":' + g.data.Coins, '"Coins":99999999');
  ok(tampered.data !== packed.data, "tạo được bản lưu bị sửa");
  ok(G.Save.unpack(tampered).error === "tampered", "file lưu bị sửa tay phải bị phát hiện");
  ok(G.Save.unpack("không phải json").error === "format", "file rác phải báo sai định dạng");
  G.Save.write(g.data);
  ok(G.Save.read().ok, "localStorage ghi / đọc được");
  const reloaded = G.newGame(G.Save.read().data, { rng: G.makeRng(1) });
  ok(reloaded.data.Level === g.data.Level && reloaded.data.FishBag.length === g.data.FishBag.length, "nạp lại giữ cấp và giỏ cá");

  const d = g.data;
  const summary = {
    actions,
    level: d.Level,
    caught: d.Records.TotalCaught,
    defeated: d.Records.TotalDefeated,
    coinsEarned: d.Records.CoinsEarned,
    tutorialDone: d.Tutorial.Done,
    questChain: d.Quests.ChainIndex - 1,
    quest: d.Quests.Active ? d.Quests.Active.Id + ":" + d.Quests.Active.Progress : "-",
    inv: Object.keys(d.Inventory).filter((k) => /Material|Wheat|Waste|GroundBait/.test(k)).map((k) => k + "=" + d.Inventory[k]).join(","),
    training: d.Training.Sessions,
    fights: counts.fightStart || 0,
    events: Object.keys(counts).length, gutted: counts.gutted || 0, crafted: counts.crafted || 0, sold: counts.sold || 0,
    gameMinutes: Math.round(g.now / 60),
  };
  console.log("Chơi tự động:", JSON.stringify(summary));
  ok(errors === 0, "mọi thông báo phải có chuỗi trong Lang");
  ok(actions >= 300, "chơi được vài trăm bước");
  ok(d.Records.TotalCaught >= 30, "bắt được cá (" + d.Records.TotalCaught + ")");
  ok(d.Records.TotalDefeated >= 3, "hạ được cá phản kháng (" + d.Records.TotalDefeated + ")");
  ok(d.Level >= 3, "lên được cấp (" + d.Level + ")");
  ok(d.Records.CoinsEarned > 0 && d.Coins !== startCoins, "kiếm được xu");
  ok(d.Tutorial.Done && !d.Tutorial.Skipped, "làm xong hướng dẫn tân thủ");
  ok(d.Quests.ChainIndex >= 2, "trả được nhiệm vụ của Bà Năm");
  ok(d.Training.Sessions >= 1, "hoàn thành buổi tập");
  ok(d.Pearls === 0, "không có cách kiếm ngọc trai trong game (chỉ từ Robux)");
  ok(counts.windup > 0 && counts.impact > 0 && counts.skillHit > 0, "giao tranh có đòn của cá và kỹ năng");
};
