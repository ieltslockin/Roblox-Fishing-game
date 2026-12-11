# Boss Thế Giới

Mỗi ngày boss **Huyết Long Ngư Vương** (cá bậc 11) trồi lên ở bến cảng vào **12:45, 18:00 và 21:00 giờ Việt Nam**.
Mỗi lần boss ở lại **30 phút**. Hết giờ mà chưa ai hạ được thì boss lặn mất.

## Diễn biến một lần boss

1. **10 phút trước giờ boss đến**, HUD hiện dòng đếm ngược `⚠ BOSS THẾ GIỚI đến sau mm:ss`.
2. **Boss xuất hiện:**
   - Boss nhảy vọt khỏi mặt nước, có sóng lan rộng.
   - Camera của mọi người rung (giảm mạnh khi bật "Giảm hiệu ứng").
   - Trời chuyển đỏ dần trong khoảng 8 giây và sóng biển to lên.
   - Hiện thông báo lớn `⚠ BOSS THẾ GIỚI XUẤT HIỆN!`.
3. **Trong lúc boss còn sống, cá thường hoảng sợ, không cắn câu.** Quăng câu (phím E hoặc chạm mặt nước) trong
   bán kính `JoinRadius` quanh boss là vào trận. Không cần mồi, giỏ cá đầy vẫn vào được.
4. **Trận đánh chung:**
   - Boss có một thanh máu chung. Thanh máu hiện trên boss (nhìn được từ xa) và trên HUD.
   - Mỗi người né làn, dùng kỹ năng, uống bình máu như giao tranh thường.
   - Boss ra đòn lên từng người theo **cấp của người đó**, nên người cấp thấp vẫn tham gia được.
   - Máu boss tăng thêm mỗi khi có người mới vào trận.
   - Bảng top sát thương hiện ở góc phải màn hình.
5. **Người ra đòn cuối** (last hit) nhận con cá boss vào giỏ, nặng 10–100 tỷ cân.
   - Bán ở tiệm: khoảng 0,5–2,3 triệu xu, cộng thêm phần thưởng từ Sức Hút.
   - Mổ ở Bàn Chế Tạo: được 3 **Huyết Lân Long Vương** (Material_11), có thể thêm 1 nhờ Sức Hút.
   - Nút "Bán cả giỏ" và "Mổ tất cả" bỏ qua cá boss. Phải bấm đúng con cá boss để bán hay mổ, tránh lỡ tay.
6. **Ai có gây sát thương cũng có quà**, gồm xu (theo cấp và phần sát thương) và vật phẩm tiêu hao.
   - Boss bỏ đi vẫn có quà, nhưng nhân `LeftMult`.
   - Quà boss **không bao giờ có ngọc trai**. Test `boss: quà cho mọi người gây sát thương` kiểm luật này.
   - Tên người ra đòn cuối được thông báo cho cả server.

## Trang bị từ nguyên liệu boss

Tab **Trang bị** ở Bàn Chế Tạo. Mỗi công thức cần `Material_11` (nguyên liệu boss) cộng `Material_10`.
Khai báo trong `src/shared/CraftData.luau` (`GEAR_RECIPES`).

| Thành phẩm | Bậc | Nguyên liệu boss | Nguyên liệu cấp 10 |
| --- | --- | --- | --- |
| Cần Long Vương (`Rod_10`) | 10 | 1 | 12 |
| Móc Thần Hải (`Hook_10`) | 10 | 1 | 10 |
| Cần Huyết Long (`Rod_11`) | 11 | 4 | 25 |
| Móc Nanh Long Vương (`Hook_11`) | 11 | 3 | 20 |
| Giáp Huyết Lân (`Armor_5`) | 11 | 4 | 25 |
| Bùa Mắt Long Vương (`Charm_5`) | 11 | 3 | 20 |

Cần và móc cấp 10 vẫn mua được bằng ngọc trai ở tiệm như cũ. Chế tạo là thêm một cách để có chúng.

Chỉ số đồ bậc 11 nằm trong `src/shared/ItemData.luau`, khối "Bậc 11". `ItemData.MaxTier` vẫn là 10, bậc 11 dùng
`ItemData.BossTier`. `Rarities[11]` đọc qua metatable nên `#Rarities` vẫn bằng 10, các vòng lặp 1..10 cũ không đổi.

## Chỉnh lịch, máu, quà

Mọi con số nằm trong `Config.WorldBoss` (`src/shared/Config.luau`).

| Muốn chỉnh | Trường |
| --- | --- |
| Bật / tắt boss | `Enabled` |
| Giờ xuất hiện | `Schedule = { { 12, 45 }, { 18, 0 }, { 21, 0 } }` (giờ, phút theo giờ Việt Nam) |
| Múi giờ | `UtcOffsetHours` (7 = Việt Nam) |
| Boss ở lại bao lâu | `Duration` (giây) |
| Đếm ngược trước bao lâu | `WarningSeconds` |
| Chỗ boss trồi lên | Đặt một Part gắn tag `WorldBossSpawn` trong map; không có thì dùng `Position` |
| Bán kính quăng câu để vào trận | `JoinRadius` |
| Máu | `BaseHP` + mỗi người vào trận cộng `HpPlayerMult` × máu cá bậc 10 cùng cấp người đó |
| Sát thương boss | `DamageMult`, `DamageLevelBonus` (đòn tính theo cấp người chơi + bonus) |
| Giá bán cá boss | `BasePrice` (× `Rarities[11].PriceMult` = 6500 × hệ số cân nặng) |
| Nguyên liệu khi mổ | `GutYield` |
| Xu thưởng | `RewardBase × cấp ^ RewardLevelExponent × (RewardMin + (1 − RewardMin) × min(1, phần sát thương × số người))` |
| Vật phẩm thưởng | `RewardItems` (`{T}` = bậc theo cấp người chơi, 1..10) |
| Quà khi boss bỏ đi | `LeftMult` |
| Rung màn hình / đổi màu trời | `ShakeIntensity`, `ShakeSeconds`, `SkyFadeSeconds` |

Mọi server tính giờ theo `os.time()` (UTC) nên boss xuất hiện cùng lúc ở mọi server. Không cần MessagingService.

Nếu map do bạn dựng tay (không dùng map mẫu), trời vẫn chuyển đỏ qua `Lighting`. Hiệu ứng Atmosphere chỉ có khi
map mẫu đã gọi `Environment.apply()`.

## Thử trong Studio

1. Bấm **Play** (hoặc **Test → Start** với 2–3 người chơi để thử đánh chung).
2. Mở bảng **THỬ**. Nút "🐉 Gọi boss" gọi boss ngay. Nút "⏭ Bỏ qua boss" cho boss đang có bỏ đi; nếu chưa có boss
   thì bỏ qua lần kế tiếp.
3. Đứng trên cầu tàu bến cảng, quăng câu về phía boss.
4. Những chỗ cần xem tận mắt:
   - Mô hình boss to, đỏ đen, mắt đỏ phát sáng, nhảy lên khi xuất hiện, lặn đi khi bỏ đi.
   - Trời chuyển đỏ rồi trở lại bình thường.
   - Camera rung.
   - Thanh máu trên boss và trên HUD, bảng top sát thương.
   - Thông báo tên người ra đòn cuối.
   - Cá boss nằm trong giỏ, bán hoặc mổ được.
   - Tab Trang bị ở Bàn Chế Tạo.

## Đề xuất Max Players

Trong **Game Settings → Places → Server Fill / Max Players**, nên đặt **20–30 người**.

- Mỗi người đánh boss có trận riêng ở server: đòn, mana, làn. Chi phí nhỏ.
- Phần nặng nhất là mô hình boss chung và các mô hình cá của giao tranh thường. Mô hình được server di chuyển mỗi
  khung hình rồi gửi cho mọi client.
- Trên 30 người: bến cảng chật, bảng top dài, lượng dữ liệu mạng tăng.

## Mã nguồn

| File | Việc |
| --- | --- |
| `src/shared/WorldBossData.luau` | Phần thuần, test được: lịch, máu chung, đòn cuối, quà, trạng thái câu cá khi có boss |
| `src/server/Services/WorldBossService.luau` | Vòng đời Idle → Warning → Active → Defeated / Left; mô hình boss; phát quà |
| `src/server/Services/CombatService.luau` | `StartBossFight`, `EndBossFights`, `BroadcastBossHP`: trận riêng từng người, máu chung |
| `src/server/Services/FishingService.luau` | Quăng gần boss thì vào trận; cá thường hoảng sợ |
| `src/server/World/Environment.luau` | `Environment.setBossMode`: trời đỏ, sóng lớn |
| `src/server/Visuals/FishVisuals.luau` | `buildBossModel`: mô hình FishBuilder phóng to, thanh máu lớn |
| `src/client/Controllers/WorldBossController.luau` | HUD, rung camera, sóng |
| `src/shared/Lang/WorldBoss.luau` | Chữ song ngữ |

Client đọc trạng thái boss ở 3 chỗ:

- Attribute của `ReplicatedStorage.WorldBossState`: `Phase`, `NextAt`, `EndsAt`, `HP`, `MaxHP`, `LastHitter`, `Top`.
- Model `WorldBoss` trong workspace: `WorldBoss`, `HP`, `MaxHP`, `EndsAt`, `LastHitter`.
- Net `WorldBoss` (server → mọi client): `Warning`, `Spawn`, `Defeated`, `Left`, `Reward`.

Không có remote mới từ client lên server. Vào trận đi qua `Cast` / `AutoFish` sẵn có. Lệnh thử đi qua `DevCommand`
sẵn có. Cả hai đã có RateLimit và Guard.
