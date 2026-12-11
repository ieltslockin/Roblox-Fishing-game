# Yêu cầu từ phiên đồ họa gửi phiên hệ thống

Phiên đồ họa không sửa file của phiên hệ thống. Dưới đây là những thay đổi nhỏ giúp phần hình ảnh chạy đúng hoặc đẹp hơn. Mọi mục đều **không bắt buộc**: phần hình ảnh đã có cách dự phòng.

## 1. Truyền cấp cần câu cho `FishingVisuals.createVisuals`

`FishingService` đang gọi `FishingVisuals.createVisuals(character, bobberPosition)`. Đề nghị truyền thêm tham số thứ 3 là id cần đang trang bị:

```lua
Visuals = FishingVisuals.createVisuals(character, bobberPosition, data.Equipped.Rod),
```

Cách khác: đặt `player:SetAttribute("EquippedRod", data.Equipped.Rod)` mỗi khi đổi trang bị.

Hiện tại `FishingVisuals` dò lần lượt: tham số thứ 3, attribute `EquippedRod`, rồi tự `require` PlayerService để đọc `GetData(player).Equipped.Rod` (chỉ đọc). Nếu không đọc được thì dùng cần cấp 1.

## 2. Truyền `Tier` vào info của cutscene

Trong `CombatController.cutsceneInfo`, đề nghị thêm `Tier = fight.Tier`. Cutscene `FishIntro` đổi hiệu ứng theo độ hiếm.

Hiện tại cutscene suy ra độ hiếm từ `RarityName` (khớp `Name` hoặc `NameEn`) hoặc từ `Color`. Cách này vẫn chạy, nhưng truyền thẳng `Tier` thì chắc chắn hơn.

## 3. Khóa song ngữ cho chữ trên map (`shared/Lang/World.luau`)

Biển hiệu, bảng tên trên map do server dựng nên chỉ có một thứ tiếng. Biển cổng vùng đã ghi cả tên Việt và tên Anh.

Nếu muốn mọi biển tự đổi theo ngôn ngữ người chơi, phiên hệ thống thêm các khóa dưới đây vào `shared/Lang/World.luau`. Sau đó phiên đồ họa sẽ gắn attribute `LocKey` lên các TextLabel tương ứng; LanguageController sẽ tự dịch.

Lưu ý: chưa thêm khóa thì phiên đồ họa **không** gắn `LocKey`, vì khóa thiếu sẽ hiện nguyên chuỗi khóa ra màn hình.

| Khóa | vi | en (gợi ý) |
| --- | --- | --- |
| `World.Outhouse` | 🚽 NHÀ XÍ (thu phân thải) | 🚽 OUTHOUSE (collect waste) |
| `World.WheatField` | 🌾 RUỘNG LÚA MÌ | 🌾 WHEAT FIELD |
| `World.CraftSign` | BÀN CHẾ TẠO & THỚT MỔ CÁ | CRAFTING BENCH & GUTTING BOARD |
| `World.QuestBoard` | 📜 BẢNG NHIỆM VỤ | 📜 QUEST BOARD |
| `World.GuideBoard` | (nội dung bảng hướng dẫn cạnh chỗ hồi sinh) | (bản tiếng Anh) |
| `World.ServicePond` | HỒ CÂU DỊCH VỤ ANH PHÁT | ANH PHAT'S FISHING POND |

## 4. (Tùy chọn) Chuyển chuyển động cá sang client

`FishVisuals.animateFish` đang chạy trên server mỗi Heartbeat, dùng `BulkMoveTo`. Nếu trong Studio thấy cá bị giật, có thể làm thế này:

1. Server chỉ gửi trạng thái (Phase, Pending, StunUntil, ShotStart, IntroStart...).
2. Một module client gọi chính các hàm dựng và chuyển động trong `FishBuilder` / `FishVisuals`.

Phiên đồ họa sẵn sàng tách module nếu được yêu cầu.

## 5. Định dạng stylua của file phiên hệ thống

`stylua --check src` hiện báo lỗi ở một số file thuộc phiên hệ thống. Phiên đồ họa chỉ chạy `stylua` trên file của mình để tránh xung đột merge. Phiên hệ thống nên tự chạy `stylua` trên các file của mình.

Lưu ý thêm: stylua cài bằng `cargo install stylua` cần bật tính năng `luau` mới đọc được cú pháp Luau (`if … then … else`, `::`):

```bash
cargo install --locked stylua@2.6.0 --features luau --force
```

## 6. Lighting trong `default.project.json`

Phiên đồ họa đã thêm khối `Lighting` vào `default.project.json`. Lý do: `Technology = Future` không đặt được bằng script, nên phải đặt qua Rojo. Đây là phần "Lighting" thuộc phạm vi đồ họa.

Khối này gồm `Technology = Future`, `ClockTime`, `Brightness`, đổ bóng. Nếu phiên hệ thống cần sửa file này, xin giữ nguyên khối đó.
