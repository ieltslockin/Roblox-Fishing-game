# Thiết kế game — Thị Trấn Câu Cá

Tài liệu này mô tả luật chơi đang chạy trong code. Mọi con số nằm ở `src/shared/Config.luau` (và `Rarities`, `ItemData`, `SkillData`, `ZoneData`), nên khi chỉnh số thì sửa ở đó rồi chạy lại `lune run tests/balance`.

## 1. Vòng lặp chính

1. Gom nguyên liệu: phân thải ở nhà xí, lúa mì ở ruộng.
2. Chế mồi nền ở Bàn Chế Tạo.
3. Ra bãi câu, theo thứ tự:
   - **G** rải mồi nền để tạo bọt nước.
   - **R** gắn mồi câu.
   - **E** thả câu vào bọt nước.
4. Cá cắn câu thì nhấp/nhả để kéo cá (mini-game).
5. Cá yếu lên bờ luôn. Cá đủ mạnh (cấp ≥ 6) sẽ phản kháng và mở **giao tranh**. Chỉ hạ được cá trong giao tranh mới có kinh nghiệm.
6. Bán cá lấy **xu** (Ông Tư), hoặc mổ cá lấy **nguyên liệu** để chế mồi nền và mồi câu cấp cao hơn.
7. Dùng xu và ngọc trai để mạnh lên: trang bị, kỹ năng, tinh hoa, rèn luyện. Từ đó câu được cá hiếm hơn ở vùng biển sâu hơn.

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
  - Ở nơi nào cũng tập được 2 chỉ số bất kỳ. Nút ＋ đưa tới nơi gợi ý: Gym cho STR/VIT, Võ Đường cho END/CHA, Ngồi Thiền cho INT/LUK.
- **Tinh hoa** (ngọc trai, tiền cứng): +5 điểm mỗi lần, tối đa 40 lần mỗi chỉ số. Giá = 20 + 10 × số tinh hoa đã mua.
- **Trang bị**: cần, móc, giáp, bùa cộng chỉ số và sức mạnh.

### Bảng nhân vật (phím C)

Cuối mỗi dòng chỉ số có nút **＋**. Bấm vào sẽ hiện 2 lựa chọn:

- **Lên cấp**:
  - Còn điểm thì cộng ngay (+1 / +5).
  - Nút **🎣 Đi câu cá** dịch chuyển thẳng tới bãi câu hợp cấp.
- **Rèn luyện**: nút **📍 Tới <nơi tập>** dịch chuyển tới chỗ huấn luyện viên và mở sẵn cửa sổ tập với chỉ số đó.

## 3. Tiền tệ

- **Xu** (tiền mềm, tăng sức mạnh nhẹ). Có được từ bán cá và nhiệm vụ truy nã. Dùng để:
  - mua trang bị cấp 1–7,
  - nâng kỹ năng,
  - trả tiền buổi rèn luyện,
  - mua bình máu và mồi.
- **Ngọc trai** (tiền cứng, tăng sức mạnh mạnh). Nguồn có được:
  - bắt cá độ hiếm 6–10 (+1/1/2/3/5),
  - mốc cấp (mỗi 5 cấp +5),
  - nhiệm vụ,
  - gói Robux.

  Dùng để mua tinh hoa và trang bị cấp 8–10.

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
  - Mồi nền cấp N = nguyên liệu cấp N−1 + lúa mì.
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

- Giao diện 2D đơn giản; công sức dồn vào animation và cảm giác chơi.
- Mọi cửa sổ có nút **✕**. Bấm ra ngoài cửa sổ (vào nền mờ) cũng đóng, nên người chơi không bao giờ bị kẹt.

## 10. Tiến trình (~2000 giờ để max mọi thứ)

Kết quả `lune run tests/balance` cho một người chơi điển hình, không nạp tiền, chơi 3 giờ/ngày:

| Mốc | Giờ chơi |
| --- | --- |
| Cấp 10 | ~4 |
| Cấp 20 (mở Biển Khơi) | ~47 |
| Cấp 50 (mở Vực Thẳm) | ~356 |
| Đủ trang bị | ~376 |
| Đầy rèn luyện (giới hạn theo ngày: 150 buổi) | ~456 |
| 6 kỹ năng cấp 20 | ~800 |
| Đầy tinh hoa | ~1890 |
| Cấp 100 | ~2010 |

**Đây là ước lượng.** Tay người chơi được giả định trong bảng `ASSUME` ở đầu `tests/balance.luau`, chẳng hạn né được 80% đòn hay mất 9 giây kéo một con cá. Sau khi chơi thử thật, chỉnh lại các giả định đó cho khớp rồi chạy lại.

Muốn thử nhanh một thông số mà không sửa code:

```bash
lune run tests/balance -- --summary --set Balance.XpExponent=2.5 --set Rarities.10.PearlBonus=8
```

## 11. Kiếm tiền (Robux)

- Gói ngọc trai: 50 / 300 / 1000. Ở cuối game, người chơi kiếm khoảng 200–250 ngọc mỗi giờ.
- Thẻ VIP (Game Pass) và Gói Tháng (Developer Product, 30 ngày): rèn luyện 2 buổi/ngày.
- Roblox Premium cũng tính là Premium.
- ID sản phẩm điền vào `Config.Premium` và `Config.DeveloperProducts` sau khi tạo trên Creator Hub (xem `docs/PUBLISHING.md` ở nhánh `deploy`).
