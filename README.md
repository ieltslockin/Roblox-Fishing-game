# Thị Trấn Câu Cá (Roblox)

Game Roblox 3D lai giữa **câu cá** và **đánh nhau**. Nhân vật sống ở một thị trấn ven biển, chỉ cần **bấm / chạm vào mặt nước** là nhân vật tự rải mồi nền → gắn mồi → thả câu, rồi giữ để kéo cá. Cá mạnh sẽ phản kháng và đưa người chơi vào giao tranh.

Code viết bằng **Luau**, đồng bộ vào Roblox Studio bằng **Rojo**.

## Có cần tải Roblox Studio không?

**Có.** Code có thể viết ngoài Studio (VS Code + Rojo), nhưng các việc sau cần Roblox Studio (Windows/macOS):

- chạy thử game (Play / Start Server với nhiều người chơi),
- publish game lên Roblox,
- bật **API Services** (DataStore) trong Game Settings → Security để lưu dữ liệu người chơi,
- tạo Developer Product / Game Pass (gói ngọc trai, gói tháng, VIP) rồi dán ID vào `src/shared/Config.luau`,
- upload animation, mesh, âm thanh (lấy AssetId để dùng trong code).

## Cài đặt

1. Cài [Rokit](https://github.com/rojo-rbx/rokit), sau đó trong thư mục repo chạy `rokit install`. Lệnh này cài rojo, selene, stylua và lune theo phiên bản ghi trong `rokit.toml`.
2. Cài plugin Rojo cho Roblox Studio.
3. Chạy `rojo serve`. Trong Studio, mở một Baseplate rồi bấm **Connect** trong plugin Rojo.
4. Bấm Play. Nếu Workspace chưa có Model tên `Map`, server sẽ tự dựng map mẫu.

Các lệnh kiểm tra:

```bash
selene src
```

```bash
stylua --check src
```

```bash
rojo build -o game.rbxlx
```

```bash
lune run tests/run
```

## Điều khiển

Chủ yếu bằng **chuột (máy tính) hoặc chạm (điện thoại)**:

- **Chạm / bấm vào mặt nước**: nhân vật tự rải mồi nền (nếu chưa có bọt nước), gắn mồi (nếu chưa gắn) rồi thả câu đúng chỗ chạm. Chạm lần nữa khi đang chờ cá = thu câu.
- **Giữ chuột / giữ ngón tay**: kéo cá; thả ra khi dây đỏ hoặc cá giãy.
- Hết mồi nền: tự hiện bảng cách kiếm (thu phân, gặt lúa, chế ở Bàn Chế Tạo) kèm nút 📍 dịch chuyển.
- Giao tranh: nút ◀ ▶ to để né, nút kỹ năng tròn to để đánh.
- Lần đầu vào game có **hướng dẫn khởi đầu** 8 bước (bỏ qua được), xong thì mở nhiệm vụ của Bà Năm.

Phím tắt cho máy tính:

| Phím | Việc |
| --- | --- |
| G | Rải mồi nền. Mồi nền tạo **bọt nước**; chỉ khi thả câu vào bọt nước mới câu được cá, không thì chỉ được giày rách |
| R | Gắn mồi câu vào cần |
| E | Thả câu / thu câu. Khi cá cắn: giữ E, chuột trái hoặc nút KÉO để kéo, nhả ra khi dây căng |
| F | Tương tác: Ông Tư (tiệm), Bà Năm (nhiệm vụ), Bàn Chế Tạo, Nhà Xí, Ruộng Lúa, nơi tập luyện |
| A / D | Né sang làn trái / phải khi giao tranh |
| 1-6 | Kỹ năng. Kỹ năng 1 là "Quất Cần" (mặc định); kỹ năng mạnh có cutscene |
| H | Uống bình máu |
| C / B / I | Bảng nhân vật / Giỏ cá / Túi đồ |
| 🌐 | Đổi ngôn ngữ Tiếng Việt / English (lần đầu vào game sẽ hỏi chọn) |

Mọi cửa sổ có nút ✕. Bấm ra ngoài cửa sổ cũng đóng.

Trong bảng nhân vật, nút **＋** cuối mỗi chỉ số cho 2 lựa chọn:

- **Lên cấp** (cộng đơn vị): dịch chuyển tới bãi câu.
- **Rèn luyện** (cộng %): dịch chuyển tới nơi tập.

Trong cửa sổ chế tạo, nút **📍** đưa tới nơi lấy nguyên liệu còn thiếu.

Luật chơi và các con số cân bằng: xem [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md).

## Song ngữ

- Chữ giao diện nằm trong `src/shared/Lang/<Phần>.luau`, mỗi khóa có dạng `{ vi = "...", en = "..." }`.
  - Client: dùng `Locale.T("Phần.Khóa", ...)`.
  - Server: dùng `PlayerService:Lang(player).t(...)`, vì mỗi người chơi có thể chọn một ngôn ngữ khác nhau.
- Dữ liệu dùng trường `Name` / `NameEn`, `Desc` / `DescEn`.
- Chữ trong thế giới 3D: gắn attribute `LocKey` lên TextLabel hoặc Humanoid. Khóa của phần này nằm ở `Lang/World.luau`.
- `lune run tests/run` báo lỗi nếu:
  - một khóa thiếu bản dịch,
  - hai bản dịch khác ký hiệu `%d` / `%s`,
  - code dùng một khóa chưa khai báo.

## Cân bằng

`lune run tests/balance` mô phỏng một người chơi điển hình **không nạp tiền** và in số giờ cần để đạt từng mốc. Mục tiêu là khoảng 2000 giờ để max cấp, kỹ năng, rèn luyện và đồ bán bằng xu. Ngọc trai (tiền cứng) chỉ có khi nạp Robux; báo cáo in thêm số ngọc cần để mua hết đồ ngọc và tinh hoa. Muốn thử một thông số mà không sửa code:

```bash
lune run tests/balance -- --summary --set Balance.XpExponent=2.5
```

## Cấu trúc

```
src/
  shared/            -> ReplicatedStorage.Shared  (dữ liệu & công thức dùng chung)
  server/            -> ServerScriptService.Server
    Main.server.luau     khởi động các service
    Services/            logic server (dữ liệu, câu cá, giao tranh, chế tạo, cửa hàng, nhiệm vụ, ...)
    World/MapBuilder     dựng map mẫu bằng code
    Visuals/             hình ảnh phía server (mô hình cá, cần câu, phao, bọt nước)
  client/            -> StarterPlayerScripts.Client
    Main.client.luau     khởi động các controller
    Controllers/         logic & giao diện client
    Visuals/             hình ảnh phía client (hiệu ứng giao tranh, hoạt ảnh nhân vật)
    UI/                  bộ công cụ giao diện (UIKit, Theme, Icons)
ui-assets/           ảnh atlas biểu tượng 2D + script tạo lại (xem docs/UI_ICONS.md)
tests/               kiểm thử bằng Lune (dữ liệu, công thức, mini-game kéo cá, cân bằng tiến trình)
docs/                tài liệu thiết kế
```

## Phân công giữa các phiên làm việc

Hai phiên làm song song. Để tránh sửa đè lên nhau, mỗi phiên chỉ sửa phần của mình.

| Phần | Ai làm | File |
| --- | --- | --- |
| **Hệ thống**: chỉ số, cân bằng, câu cá, giao tranh, chế tạo, cửa hàng, nhiệm vụ, tập luyện, tiền tệ, lưu dữ liệu, giao diện (UI) | phiên hệ thống, nhánh `main` | `src/shared/*` (trừ phần hình ảnh của `FishData`), `src/server/Services/*`, `src/client/Controllers/*` (trừ `CutsceneController`), `src/client/UI/*`, `tests/*` |
| **Đồ họa**: thị trấn/map, mô hình cá, hiệu ứng, animation, cutscene, các loài cá | phiên đồ họa, nhánh `graphics` | `src/server/World/*`, `src/server/Visuals/*`, `src/client/Visuals/*`, `src/client/Controllers/CutsceneController.luau`, `src/shared/Lang/World.luau`, danh sách loài & trường hình ảnh trong `src/shared/FishData.luau`, `assets/*` (nếu thêm) |

**Hợp đồng giữa hai phần**: tag, attribute và chữ ký các hàm hình ảnh. Chi tiết ở đầu các file `World/MapBuilder.luau`, `Visuals/*.luau` và `CutsceneController.luau`. Logic chỉ gọi các hàm đó; phần hình ảnh không được đổi luật chơi.

## Phát hành

Hướng dẫn đưa game lên Roblox (tạo experience, sản phẩm, API key, độ tuổi, ngôn ngữ, mở công khai): [docs/PUBLISHING.md](docs/PUBLISHING.md).

- Kiểm tra trước khi phát hành: `bash scripts/preflight.sh`
- Xuất bản qua Open Cloud: `bash scripts/publish.sh` (cần `ROBLOX_API_KEY`, `UNIVERSE_ID`, `PLACE_ID`)
- GitHub Actions: workflow **Publish to Roblox** (bấm tay hoặc đẩy tag `v*`)
