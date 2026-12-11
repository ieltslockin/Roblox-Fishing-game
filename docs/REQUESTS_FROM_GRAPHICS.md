# Yêu cầu từ phiên đồ họa gửi phiên hệ thống

Phiên đồ họa không sửa file của phiên hệ thống. Dưới đây là những thay đổi nhỏ giúp phần hình ảnh chạy đúng hoặc đẹp hơn. Mọi mục đều **không bắt buộc**: phần hình ảnh đã có cách dự phòng.

## 1. Truyền cấp cần câu cho `FishingVisuals.createVisuals` — ĐÃ LÀM (main 8023c84)

`FishingService` truyền `rodId` làm tham số thứ 3. Các cách dự phòng cũ trong `FishingVisuals` vẫn còn.

## 2. Truyền `Tier` vào info của cutscene — ĐÃ LÀM (main 8023c84)

`CombatController.cutsceneInfo` truyền `Tier = fight.Tier`. Cutscene `FishIntro` ưu tiên dùng giá trị này.

## 3. Song ngữ chữ trên map — ĐÃ LÀM

Phiên đồ họa đã làm xong phần này (`shared/Lang/World.luau` do phiên đồ họa sở hữu):

- Biển hiệu, cổng vùng, bảng hướng dẫn và các billboard đều có `LocKey`, tổng 131 chữ.
- Tên NPC có `LocKey` trên Humanoid.
- Nhãn tên cá giao tranh dùng khóa `World.Fish_<Id>` và `World.Rarity_<n>`.
- Nhãn bọt nước dùng `World.ChumLabel`.
- Chữ trong cutscene dùng `World.Cutscene*`.

Khi thêm loài cá mới, cần thêm khóa `Fish_<Id>` vào `World.luau`. Nếu thiếu khóa, nhãn sẽ giữ tên tiếng Việt.

Khóa `World.Outhouse` và `World.ServicePond` do phiên hệ thống tạo trước vẫn được giữ để tương thích.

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

## 7. Hoạt ảnh chế tạo / mổ cá / tập luyện (đã làm phía đồ họa)

Module mới `src/client/Visuals/CharacterActivities.luau` (khởi động trong `CharacterFX.init`) đọc các attribute trên Model nhân vật của **mọi** người chơi. Vì vậy người chơi khác cũng thấy:

- `CraftAction` = `"Craft"` | `"Gut"` và `CraftItem` = Id vật phẩm làm ra. Khi `CraftAction` về `nil` thì vật phẩm bật lên theo màu độ hiếm và hiện tên.
- `TrainingFacility` = `"Gym"` | `"Dojo"` | `"Meditation"`.

Phiên hệ thống cần:

1. Đặt attribute đúng như trên. Đồ họa không cần sự kiện `CraftAction` của World; nếu có thì cũng không sao.
2. Thêm `Config.Crafting.ActionTime` (2.2) và `Config.Crafting.GutActionTime` (1.6). Nếu thiếu, đồ họa tự dùng 2.2 / 1.6. Thời lượng chỉ dùng để quyết định có bật vật phẩm hay không (lượt bị hủy giữa chừng thì không bật) và để đổi màu bát mồi.
3. `CharacterFX.setTraining(facility)` vẫn hoạt động như cũ (TrainingController gọi). Khi đã có attribute `TrainingFacility` thì attribute được ưu tiên.

Hành vi: nhân vật di chuyển thì dừng ngay và gỡ đạo cụ. Với chính người chơi thì xét `Humanoid.MoveDirection`; với người khác thì xét vận tốc. Tập luyện tự tiếp tục sau khi đứng yên khoảng 0.35 s. Lượt chế tạo bị hủy vì đi lại thì không chạy lại.

Không có camera cận cảnh khi chế tạo, vì cửa sổ Bàn Chế Tạo đang che giữa màn hình. Đổi camera lúc đó chỉ gây rối.
