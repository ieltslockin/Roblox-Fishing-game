# Thiết kế game — Thị Trấn Câu Cá

Tài liệu này mô tả luật chơi đang chạy trong code. Mọi con số nằm ở `src/shared/Config.luau` (và `Rarities`, `ItemData`, `SkillData`, `ZoneData`), nên khi chỉnh số thì sửa ở đó rồi chạy lại `lune run tests/balance`.

## 1. Vòng lặp chính

1. Gom nguyên liệu: phân thải ở nhà xí, lúa mì ở ruộng.
2. Chế mồi nền ở Bàn Chế Tạo.
3. Ra bãi câu, **bấm chuột (máy tính) hoặc chạm (điện thoại) vào mặt nước**. Nhân vật tự làm từng bước ngay tại chỗ chạm:
   - rải mồi nền tạo bọt nước (nếu chỗ đó chưa có bọt),
   - gắn mồi câu (nếu chưa gắn),
   - thả câu vào bọt nước.

   Hết mồi nền thì hiện bảng **cách kiếm mồi nền**: thu phân ở nhà xí, gặt lúa, rồi chế ở Bàn Chế Tạo, mỗi chỗ có nút 📍 dịch chuyển tới. Hết mồi câu thì hiện bảng mua / chế mồi câu. Phím **G / R / E** vẫn dùng được như phím tắt.
4. Cá cắn câu thì **giữ chuột / giữ ngón tay** để kéo, thả ra khi dây đỏ hoặc cá giãy (mini-game).
5. Kinh nghiệm của cá tăng theo cấp cá **và theo bậc**: cùng cấp, bậc càng cao càng nhiều kinh nghiệm (`Config.Balance.FishXpTierMult`, bậc 10 = 3,5 lần bậc 1).
   Cá bậc 1–2 (Thường, Khá) không có máu, không phản kháng: lên bờ luôn và cho **kinh nghiệm câu** (= kinh nghiệm hạ cá × `Config.Fishing.CatchXpMultiplier`, tối thiểu 1). Cá từ bậc 3 (Hiếm) trở lên phản kháng và mở **giao tranh**; phải thắng mới câu được, và cho kinh nghiệm đầy đủ.
6. Bán cá lấy **xu** (Ông Tư), hoặc mổ cá lấy **nguyên liệu** để chế mồi nền và mồi câu cấp cao hơn.
7. Dùng xu để mạnh lên: trang bị, kỹ năng, rèn luyện (ngọc trai nạp từ Robux mua thêm tinh hoa và đồ cấp 8–10). Từ đó câu được cá hiếm hơn ở vùng biển sâu hơn.

Thả câu khi **không có bọt nước** thì chỉ câu được giày rách, kèm thông báo nhắc rải mồi nền.

## 2. Sáu chỉ số

Mỗi chỉ số quyết định đúng **một** mặt của nhân vật:

| Chỉ số | Tác dụng |
| --- | --- |
| ⚔ Sức Mạnh (STR) | sát thương lên cá |
| ❤ Sinh Lực (VIT) | máu, để chịu các đòn **diện rộng không né được** |
| 💪 Bền Bỉ (END) | độ bền khi kéo cá; hết độ bền thì nhân vật **buông cần** |
| 🔮 Tinh Thần (INT) | mana và tốc độ hồi mana; kỹ năng tốn mana |
| 🍀 May Mắn (LUK) | độ hiếm của cá câu được, tỉ lệ chế tạo ra đồ ★ Tốt / ★★ Hoàn Hảo |
| ✨ Sức Hút (CHA) | giá bán cá, cơ hội được thêm nguyên liệu khi mổ cá |

**Tổng một chỉ số** = ⌊(gốc + điểm lên cấp + tinh hoa + trang bị) × (1 + % rèn luyện)⌋.

Có 4 cách tăng chỉ số:

- **Lên cấp** (cộng theo đơn vị): mỗi cấp được 3 điểm, tự chia. Cách duy nhất để lên cấp là câu và hạ cá.
- **Rèn luyện** (cộng theo %): Gym, Võ Đường hoặc Ngồi Thiền.
  - Trả xu, đứng trong khu tập 15 phút, chọn 2 chỉ số khác nhau.
  - Mỗi buổi +1% cho mỗi chỉ số đã chọn, tối đa +50% mỗi chỉ số.
  - Mỗi ngày 1 buổi; có Roblox Premium, Thẻ VIP hoặc Gói Tháng thì 2 buổi.
  - Ngày mới bắt đầu lúc 0h giờ Việt Nam.
  - Được rời khu tập làm việc khác (đồng hồ tạm dừng, kể cả khi đang câu cá / giao tranh), nhưng phải tập **đủ 15 phút trong cùng ngày**. Qua 0h mà chưa xong thì buổi tập bị hủy: mất tiến độ, **không hoàn xu**, chỉ số không tăng. Vì vậy trong ngày còn dưới 15 phút thì không cho bắt đầu buổi mới.
  - Ở nơi nào cũng tập được 2 chỉ số bất kỳ. Nút ＋ đưa tới nơi gợi ý: Gym cho STR/VIT, Võ Đường cho END/CHA, Ngồi Thiền cho INT/LUK.
- **Tinh hoa** (ngọc trai, tiền cứng): +5 điểm mỗi lần, tối đa 40 lần mỗi chỉ số. Giá = 20 + 3 × số tinh hoa đã mua.
- **Trang bị**: mọi món đang đeo đều cộng chỉ số, kể cả đồ khởi đầu cấp 1:
  - cần câu cộng Sức Mạnh + May Mắn,
  - móc cộng Bền Bỉ,
  - giáp cộng Sinh Lực,
  - bùa cộng nhiều chỉ số.

  Bảng nhân vật hiện phần cộng từ trang bị trên từng chỉ số.

### Bảng nhân vật (phím C)

Cuối mỗi dòng chỉ số có nút **＋**. Bấm vào sẽ hiện 2 lựa chọn:

- **Lên cấp**:
  - Còn điểm thì cộng ngay (+1 / +5).
  - Nút **🎣 Đi câu cá** dịch chuyển thẳng tới bãi câu hợp cấp.
- **Rèn luyện**: nút **📍 Tới <nơi tập>** dịch chuyển tới chỗ huấn luyện viên và mở sẵn cửa sổ tập với chỉ số đó.

## 3. Tiền tệ

- **Xu** (tiền mềm, do game làm ra, tăng sức mạnh nhẹ). Có được từ bán cá, **hướng dẫn khởi đầu, nhiệm vụ của Bà Năm** và nhiệm vụ truy nã. Dùng để:
  - mua trang bị cấp 1–7,
  - nâng kỹ năng,
  - trả tiền buổi rèn luyện,
  - mua bình máu và mồi.
- **Ngọc trai** (tiền cứng, của nhà phát hành, tăng sức mạnh mạnh). **Chỉ có khi nạp Robux** (gói ngọc). Trong game không có nguồn ngọc nào khác: cá, lên cấp, nhiệm vụ, hướng dẫn đều không cho ngọc, người mới có 0 ngọc. `tests/run` kiểm tra điều này.

  Dùng để mua tinh hoa và trang bị cấp 8–10 (cần, móc), giáp 4, bùa 3–4. Mua hết cần khoảng 17.300 ngọc cho đồ và 90.800 ngọc cho tinh hoa (chỉnh bằng `EssenceBaseCost` / `EssenceCostStep`).

## 3b. Đồ khởi đầu

3 cần câu cấp 1 (dây đứt làm gãy cần thì tự thay cần dự phòng, cái cuối cùng mới phải mang đi sửa), 60 mồi câu, 15 mồi nền, 5 bình máu nhỏ, 100 xu.

## 3c. Hướng dẫn khởi đầu (lần đầu vào game)

Sau khi chọn ngôn ngữ, bảng chào mừng hỏi **▶ Bắt đầu** hay **Bỏ qua**. Hướng dẫn có 8 bước, mỗi bước một việc, chữ rất ít, có nút 📍 dịch chuyển và mũi tên chỉ đường. Mỗi bước thưởng nhỏ bằng xu / vật phẩm (`src/shared/TutorialData.luau`):

| # | Việc | Thưởng |
| --- | --- | --- |
| 1 | Chạm mặt nước, câu con cá đầu tiên | 50 xu, 10 mồi |
| 2 | Lên cấp 2 (cá đầu tiên không giao tranh; đạt sẵn thì tự qua) | 100 xu, 2 bình máu |
| 3 | Bán cá cho Ông Tư | 100 xu |
| 4 | Thu 2 phân ở nhà xí | 50 xu |
| 5 | Gặt 2 lúa | 50 xu |
| 6 | Chế mồi nền | 3 mồi nền |
| 7 | Cộng 1 điểm chỉ số | 100 xu |
| 8 | Gặp Bà Năm | 300 xu, 3 bình máu |

Xong (hoặc bỏ qua) thì mở nhiệm vụ của Bà Năm. Người chơi cũ (cấp ≥ 3 hoặc đã câu ≥ 10 con) được tính là đã xong.

## 3d. Nhiệm vụ của Bà Năm (`src/shared/QuestData.luau`)

Chỉ thưởng xu và vật phẩm. Mục tiêu dùng chung định dạng với hướng dẫn (`src/shared/Objectives.luau`).

- **Chương Tân Thủ** (10 nhiệm vụ): chế mồi nền cấp 2 → mua cần cấp 2 → mua móc cấp 2 → nâng 1 kỹ năng → tập 1 buổi → cấp 5 → kiếm 3.000 xu → bắt 2 cá Hiếm → cấp 10 → hạ 5 cá cấp 15+. Tổng ~11.550 xu cùng mồi và bình máu.
- **Chương Hành Trình** (6 nhiệm vụ): cấp mở Biển Khơi → cá Sử Thi → hạ cá Truyền Thuyết → cấp mở Vực Thẳm → hạ cá Cổ Đại → hạ cá Vĩnh Hằng.
- **Truy Nã** mở ngay sau nhiệm vụ N06 (`Config.Bounty.UnlockAfterQuest`) và chạy **song song** với chuỗi nhiệm vụ, để đầu game có nguồn xu đều. Ở bảng của Bà Năm, người chơi chọn nhận nhiệm vụ chuỗi kế tiếp (`AcceptQuest()`) hoặc một truy nã (`AcceptQuest(bậc)`).
  - **Người chơi tự chọn bậc cá 1–10** (`QuestData.bountyOptions`), rồi câu đủ số cá đúng bậc đó: 3 con với bậc 1–7, 2 con với bậc 8–10. Cá bậc ≥ 3 phải thắng giao tranh mới tính.
  - Bậc cao hơn vùng biển đã mở thì bị khóa (`Locked`, `RequiredLevel`), vì truy nã không bỏ dở được.
  - Thưởng `50 × cấp^1.8 × hệ số bậc` xu (`Config.Bounty.TierMult`: bậc 1 = 0.3 … bậc 10 = 4.5).

## 4. Cá

**10 độ hiếm**, từ hiếm ít tới hiếm nhất: Phổ Thông, Khá, Hiếm, Tinh Anh, Sử Thi, Truyền Thuyết, Thần Thoại, Cổ Đại, Thần Thánh, Vĩnh Hằng.

- Độ hiếm càng cao thì cá càng mạnh, bán càng đắt và cho nguyên liệu càng cao cấp.
- **Mồi nền cấp N** chỉ kéo cá độ hiếm N−3 … N, và bị chặn trên bởi vùng biển.
- May Mắn dồn tỉ lệ về phía các độ hiếm cao trong khoảng đó.
- Móc câu yếu hơn độ hiếm của cá thì cá giãy mạnh hơn khi kéo.

| Vùng biển | Cấp mở | Độ hiếm tối đa |
| --- | --- | --- |
| Bến Cảng | 1 | 4 |
| Biển Khơi | 20 | 7 |
| Vực Thẳm | 50 | 10 |

## 5. Giao tranh

- Cá ở dưới nước bắn đòn lên. Mỗi đòn đều có **báo hiệu** trước, người chơi đổi làn (A/D) để né.
- Có 2 đòn **diện rộng** phủ cả 3 làn và **không thể né**: Sóng Thần, Tiếng Gầm Vực Sâu. Với hai đòn này phải chịu đòn bằng máu (VIT) và giáp.
- Có 6 kỹ năng (phím 1–6):
  - Quất Cần là kỹ năng mặc định, miễn phí mana.
  - Kỹ năng mạnh chuyển sang **cutscene**, và cá chỉ mất máu **sau** cutscene. Kỹ năng yếu không có cutscene.
- Chỉ cá Sử Thi trở lên mới có cutscene xuất hiện riêng.
- Đang giao tranh thì không dịch chuyển được.

## 6. Chế tạo & thu thập

- Có 10 cấp cho mỗi loại: cần câu, móc câu, mồi câu, mồi nền.
- Công thức mồi nền:
  - Mồi nền cấp 1 = phân thải + lúa mì.
  - Mồi nền cấp N = 2 nguyên liệu cấp N−1 + 2 lúa mì → **2 mồi nền**.
  - Mồi câu cấp N = 1 nguyên liệu cấp N−1 → **6 mồi câu**. Đã tăng từ 1 mồi nền và 3 mồi câu, để câu cá ở mọi vùng không bị lỗ.
- Mổ cá độ hiếm N được nguyên liệu cấp N. Cá to cho 2 cái; Sức Hút cho cơ hội được thêm 1.
- Mồi câu và mồi nền có 3 chất lượng: thường, ★ Tốt, ★★ Hoàn Hảo. May Mắn tăng tỉ lệ ra hàng ★.
- **Nhà xí không phải lúc nào cũng có phân**. Mỗi người chơi có kho riêng:
  - Có phân thì thu được 3, sau đó nhà xí trống 45 giây.
  - Lúc trống mà vẫn vào thì chạy **cutscene đi cầu**: nhân vật đứng yên 7 giây rồi được 2 phân thải, sau đó phải chờ 40 giây mới "mắc" lại.
- Trong cửa sổ chế tạo, nguyên liệu nào thiếu cũng có nút **📍**:
  - phân → nhà xí,
  - lúa → ruộng lúa,
  - nguyên liệu cấp N → bãi câu có cá độ hiếm N.

## 7. Dịch chuyển nhanh

- Server tìm điểm đến theo thứ tự:
  1. Part gắn tag `TeleportPoint` có attribute `Destination` (do phiên đồ họa đặt).
  2. Nếu không có, tự dò chỗ đứng hợp lệ cạnh vật thể đích.
- Màn hình tối dần rồi sáng lại.
- Hồi chiêu 3 giây.
- Không dịch chuyển được khi đang kéo cá, giao tranh hoặc đi cầu. Đang chờ cá cắn câu thì tự thu câu trước khi dịch chuyển.

## 8. Song ngữ (Tiếng Việt / English)

- Lần đầu vào game, người chơi chọn ngôn ngữ. Game đoán sẵn theo ngôn ngữ máy.
- Nút 🌐 ở góc trên đổi ngôn ngữ bất cứ lúc nào. Ngôn ngữ được lưu cùng dữ liệu người chơi.
- Chữ giao diện nằm trong `src/shared/Lang/*.luau`, mỗi khóa có `vi` và `en`.
- Dữ liệu (vật phẩm, cá, kỹ năng, nhiệm vụ) dùng trường `Name` / `NameEn`, `Desc` / `DescEn`.
- `lune run tests/run` kiểm tra:
  - mọi khóa có đủ 2 ngôn ngữ, cùng ký hiệu `%d` / `%s`;
  - mọi khóa dùng trong code đều tồn tại.

## 9. Giao diện

- Giao diện 2D **to, ít chữ**, dùng biểu tượng thay chữ. Công sức dồn vào animation và cảm giác chơi.
- Điều khiển chủ yếu bằng chuột / chạm: chạm mặt nước để câu, giữ để kéo, nút ◀ ▶ và nút kỹ năng to khi giao tranh. Phím tắt vẫn dùng được.
- Biểu tượng nằm trong ảnh atlas `ui-assets/icons_atlas.png`. Mỗi vật phẩm có ảnh 2D riêng trong `ui-assets/items_atlas.png` (xem `docs/UI_ICONS.md`). Chưa tải ảnh lên Roblox thì game dùng emoji thay thế.
- **Ấn và giữ** (hoặc chuột phải) vào bất kỳ vật phẩm nào sẽ hiện bảng thông tin: ảnh to, độ hiếm, chỉ số cộng khi đeo, thông số riêng, giá, số đang có (`src/client/UI/ItemInfo.luau`).
- Mọi cửa sổ có nút **✕**. Bấm ra ngoài cửa sổ (vào nền mờ) cũng đóng, nên người chơi không bao giờ bị kẹt.

## 10. Tiến trình (~2000 giờ để max mọi thứ, không nạp)

Kết quả `lune run tests/balance` cho một người chơi điển hình, **không nạp tiền** (0 ngọc trai), chơi 3 giờ/ngày:

| Mốc | Giờ chơi |
| --- | --- |
| Cấp 20 (mở Biển Khơi) | ~3 |
| Cấp 60 | ~45 |
| Cấp 75 | ~250 |
| Đủ trang bị bán bằng xu (cấp 1–7) | ~30 |
| Đầy rèn luyện (giới hạn theo ngày: 150 buổi) | ~457 |
| 6 kỹ năng cấp 20 | ~690 (`SkillUpgradeCostExponent` = 3.6) |
| Cấp 100 | ~1750 |

Thu nhập xu ước chừng: cấp 5 ~3,5K/giờ, cấp 20 ~28K, cấp 45 ~280K, cấp 70 ~1,25 triệu, cấp 90 ~2,5 triệu. Món đồ cấp kế tiếp mua được sau khoảng 1–2 giờ chơi (ví dụ cần câu cấp 3 giá 2.500 xu ở cấp 5). Chủ game chỉ cần số ước chừng (mốc cấp lệch ±20% là được).
- Xu chủ yếu đến từ truy nã. Bán cá chỉ có lãi nhẹ.
- Mô phỏng giả định người chơi chọn bậc truy nã cân giữa kinh nghiệm và xu.
- `--early-bounty`: giả định cũ, truy nã có từ cấp 1.
- `--debug-level N`: in XP/giờ và xu/giờ của từng cấp mồi nền khi nhân vật tới cấp N.

Đường kinh nghiệm theo mốc: `Config.Balance.XpCurve` nhân thêm vào `XpBase × cấp ^ XpExponent`, nội suy hình học giữa các mốc (cấp 1/20/60/70/75/100). Lên cấp nhanh lúc đầu, chậm hẳn từ cấp 60–75, và cấp 75 → 100 mất ~1700 giờ. `tests/run` kiểm kinh nghiệm cần để lên cấp không bao giờ giảm.

Người chơi miễn phí chỉ có móc tối đa cấp 7, nên cá cấp 8–10 kéo khó hơn (`HookOvertierPenalty` = 0.5 bậc mỗi bậc chênh) nhưng vẫn lên được cấp 100. Ngọc trai nạp mua đồ cấp 8–10 và tinh hoa giúp nhanh hơn hẳn. Thử người chơi có nạp: `--set StartingPearls=20000`.

**Đây là ước lượng.** Tay người chơi được giả định trong bảng `ASSUME` ở đầu `tests/balance.luau`, chẳng hạn né được 80% đòn hay mất 9 giây kéo một con cá. Sau khi chơi thử thật, chỉnh lại các giả định đó cho khớp rồi chạy lại.

Muốn thử nhanh một thông số mà không sửa code:

```bash
lune run tests/balance -- --summary --set Balance.XpExponent=2.5 --set Fishing.HookOvertierPenalty=0.75
```

## 11. Bảo mật

**Mọi luật chơi chạy ở server, client chỉ hiển thị.** Kẻ gian có thể sửa hoặc thay toàn bộ LocalScript và gửi bất cứ thứ gì lên RemoteEvent, nên:

- Client chỉ gửi **ý định** ("mua món X", "thả câu ở chỗ này", "dùng kỹ năng Y"). Server tự tính giá, sát thương, kinh nghiệm, cá cắn câu, kết quả kéo cá (phát lại `ReelSim` bằng seed của server), vị trí phao (kẹp khoảng cách, phải trúng mặt nước), thời gian tập...
- **Đừng bỏ logic quan trọng vào LocalScript** (`src/client`). Cái gì ảnh hưởng tới tiền, vật phẩm, cấp, chỉ số, thắng thua thì phải nằm ở `src/server/Services`. Client chỉ được dùng để vẽ, hoạt ảnh, âm thanh và gửi yêu cầu.
- Mọi remote đi qua `Net.onServerEvent`, tự động có:
  - **giới hạn tần suất** dùng chung (`src/shared/RateLimit.luau`): mỗi remote có số lần/giây trong `Net.ClientToServer`, cộng giới hạn chung `Net.GlobalRateLimit` cho mọi remote;
  - **lọc tham số** (`src/shared/Guard.luau`): chặn NaN, ±vô cực, chuỗi quá dài, Instance, hàm, bảng (trừ remote trong `Net.AllowTables`), thừa tham số;
  - `pcall` để lỗi trong handler không làm sập server.
- Handler vẫn phải tự kiểm **giá trị cụ thể**: id có tồn tại (`Guard.lookup`), số lượng (`Guard.quantity`), đứng đúng chỗ (`WorldService:IsNear`), đúng trạng thái (không đang giao tranh / đang câu), đủ tiền.
- Thêm remote mới: khai báo trong `Net.ClientToServer` kèm giới hạn/giây, rồi viết test handler trong `tests/run.luau` (xem các test "Bảo mật": nạp service với `game` giả bằng `Loader.load`).

## 12. Kiếm tiền (Robux)

- Gói ngọc trai: 50 / 300 / 1000. Đây là **nguồn ngọc duy nhất**.
- Thẻ VIP (Game Pass) và Gói Tháng (Developer Product, 30 ngày): rèn luyện 2 buổi/ngày.
- Roblox Premium cũng tính là Premium.
- ID sản phẩm điền vào `Config.Premium` và `Config.DeveloperProducts` sau khi tạo trên Creator Hub (xem `docs/PUBLISHING.md` ở nhánh `deploy`).
