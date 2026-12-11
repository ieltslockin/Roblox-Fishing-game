# Yêu cầu từ phiên giao diện (UI) gửi phiên hệ thống

Phiên UI không sửa `src/server/*` hay các file shared khác ngoài `Lang/*`. Giao diện đã có cách dự phòng cho mọi mục dưới đây, nên **không mục nào bắt buộc**.

## 1. Báo client khi AutoFish dừng giữa chừng — ĐÃ LÀM (main d704090, Fishing "AutoStopped")

Chạm nước thì client hiện huy hiệu đồng hồ "Đang chuẩn bị...". Huy hiệu tắt khi có một trong các sự kiện sau:

- `Fishing` `Casted`
- `NeedGroundBait` / `NeedBait`
- `Ended`
- 8 giây trôi qua

Hiện có một số trường hợp `runAutoFish` dừng mà không báo gì cho client: `castProblem`, `stillValid()` sai (đi xa, bị giao tranh), đang chế tạo. Khi đó huy hiệu treo tới hết 8 giây.

**Đề nghị:** gửi `Net.fireClient("Fishing", player, "AutoStopped", {})` ở các nhánh `return` đó. Client đã tắt huy hiệu với **mọi** sự kiện `Fishing` khác `GroundBait`, nên chỉ cần thêm dòng gửi, không cần sửa client.

## 2. Mở cửa hàng từ xa (tab Robux)

Nút "+" cạnh ngọc trai ở HUD mở cửa hàng ở tab Robux từ bất kỳ đâu. Mua ngọc bằng Robux không cần đứng gần tiệm, nên đã chạy được.

Các nút Cửa hàng / Chế tạo / Nhiệm vụ ở cột phải xử lý như sau:

- Đứng gần nơi đó: mở cửa sổ luôn.
- Đứng xa: dịch chuyển tới rồi tự mở.

Server vẫn kiểm tra khoảng cách như cũ. Không cần thay đổi gì.

## 3. `TrainingProgress.Expired` / `ResetIn` và khóa `Training.TooLate` / `Training.Expired`

Cửa sổ Tập luyện chỉ hiện các trường và khóa này **nếu có**. Phiên UI **không** thêm hai khóa đó vào `Lang/Training.luau` để tránh xung đột khi gộp. Phiên hệ thống thêm giúp.

## 4. (Tùy chọn) Mở rộng atlas biểu tượng

`Icons.Names` có 68 tên, nhưng atlas 8x8 chỉ chứa 64 ô. Bốn tên cuối (`Hourglass`, `Sparkle`, `Up`, `Down`) luôn hiện emoji. Đây là việc của phiên UI, ghi lại để nhớ, không cần server làm gì.
