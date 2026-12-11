# Huy hiệu (Badges)

Game trao huy hiệu Roblox bằng `BadgeService` (file `src/server/Services/BadgeService.luau`).
ID huy hiệu nằm trong `Config.Badges` (cuối `src/shared/Config.luau`). **ID = 0 thì bỏ qua** — cứ để 0 tới khi bạn tạo xong huy hiệu.

## Tạo huy hiệu

1. Vào [Creator Dashboard](https://create.roblox.com/dashboard/creations) → chọn trải nghiệm (experience) của game.
2. Mục **Associated Items → Badges → Create a Badge**.
3. Tải ảnh (512×512, PNG/JPG), đặt tên và mô tả theo bảng dưới, bấm **Create Badge**
   (mỗi trải nghiệm được tạo 5 huy hiệu miễn phí mỗi 24 giờ, sau đó mỗi huy hiệu tốn 100 Robux).
4. Mở huy hiệu vừa tạo, chép **Badge ID** trên URL / trang chi tiết, dán vào `Config.Badges`, đảm bảo huy hiệu đang **Enabled**.
5. Publish game. Người chơi cũ đạt điều kiện sẽ nhận huy hiệu ngay lần vào game kế tiếp (điều kiện kiểm lại khi vào game).

## Danh sách

| Khóa `Config.Badges` | Điều kiện | Gợi ý tên (VI / EN) |
| --- | --- | --- |
| `FirstCatch` | Lần đầu câu được cá | Cần Thủ Tập Sự / Rookie Angler |
| `WinTier5` | Thắng cá bậc 5 (hoặc cao hơn) trong giao tranh | Thợ Săn Cá Bậc 5 / Tier 5 Hunter |
| `WinTier8` | Thắng cá bậc 8 (hoặc cao hơn) | Thợ Săn Cá Bậc 8 / Tier 8 Hunter |
| `WinTier10` | Thắng cá bậc 10 | Thợ Săn Cá Bậc 10 / Tier 10 Hunter |
| `Level25` | Đạt cấp 25 | Cấp 25 / Level 25 |
| `Level50` | Đạt cấp 50 | Cấp 50 / Level 50 |
| `Level100` | Đạt cấp 100 (cấp tối đa) | Cấp 100 / Level 100 |
| `QuestChain` | Xong cả chuỗi nhiệm vụ | Hoàn Thành Chuỗi Nhiệm Vụ / Quest Chain Complete |

Tên hiển thị trong thông báo của game lấy từ `src/shared/Lang/Retention.luau` (khóa `Badge<Khóa>`), có thể đặt tên huy hiệu trên Roblox khác.

## Ghi chú

- Mỗi huy hiệu chỉ trao một lần: server ghi `data.Retention.Badges[khóa] = true` sau khi `AwardBadge` thành công,
  nên không gọi lại API mỗi lần vào game.
- `AwardBadge` lỗi (mạng, huy hiệu chưa bật) chỉ ghi cảnh báo vào log và thử lại ở lần kiểm kế tiếp.
- Cần Publish và chạy trong trải nghiệm thật: `AwardBadge` không trao được trong Studio chưa publish.
