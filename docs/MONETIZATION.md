# Kiếm tiền bằng Robux — hướng dẫn cho chủ game

Mọi ID trong `src/shared/Config.luau` đều để `0`. **ID = 0 thì món đó bị ẩn khỏi cửa hàng.**
Tạo sản phẩm trên Creator Dashboard, rồi dán ID vào đúng chỗ bên dưới, build lại (`rojo build`) và publish.

> Ngọc trai (tiền cứng) **chỉ** có được bằng Robux. Test `ngọc trai chỉ có khi nạp Robux` trong
> `tests/run.luau` sẽ báo lỗi nếu service nào khác ngoài `MonetizationService` cộng ngọc.

## 1. Danh sách sản phẩm, giá gợi ý và chỗ dán ID

### Game Pass (mua 1 lần, dùng mãi)

| Tên | Quyền lợi | Giá gợi ý | Dán ID vào |
| --- | --- | --- | --- |
| Thẻ VIP Ngư Dân | Premium (thêm buổi tập/ngày), +10% xu khi bán cá, nhãn `[VIP]` có màu ở tên và trong chat | 399 R$ | `Config.Premium.VipGamePassId` |
| Túi Cá Lớn | Sức chứa giỏ cá ×2 (60 → 120) | 149 R$ | `Config.GamePasses.BigBag.Id` |
| Kinh Nghiệm ×2 | Nhân đôi mọi kinh nghiệm nhận được | 249 R$ | `Config.GamePasses.DoubleXP.Id` |
| Bùa May Mắn | +15 May Mắn (cá hiếm hơn, đồ chế tạo tốt hơn) | 199 R$ | `Config.GamePasses.LuckyCharm.Id` |

### Developer Product (mua nhiều lần)

| Tên | Nội dung | Giá gợi ý | Dán ID vào |
| --- | --- | --- | --- |
| Túi Ngọc Nhỏ | 50 ngọc | 49 R$ | `Config.DeveloperProducts[1].ProductId` |
| Rương Ngọc | 300 ngọc | 249 R$ | `Config.DeveloperProducts[2].ProductId` |
| Kho Báu Đại Dương | 1000 ngọc | 749 R$ | `Config.DeveloperProducts[3].ProductId` |
| Rương Rồng Biển | 2500 ngọc | 1699 R$ | `Config.DeveloperProducts[4].ProductId` |
| Kho Báu Thủy Cung | 6000 ngọc | 3499 R$ | `Config.DeveloperProducts[5].ProductId` |
| Gói Khởi Đầu (1 lần/người) | 5000 xu, 30 Dế Mèn (`Bait_2`), 10 mồi nền cấp 2, 5 bình máu nhỏ, 30 ngọc | 99 R$ | `Config.StarterPack.ProductId` |
| Gói Tháng Ngư Dân | +30 ngày Premium (cộng dồn) | 199 R$ | `Config.Premium.MonthlyPassProductId` |

Gói ngọc lớn hơn thì rẻ hơn tính theo mỗi viên. Đổi số lượng hoặc tên thì sửa ngay trong `Config`
(`Name` là tiếng Việt, `NameEn` là tiếng Anh).

Gói Khởi Đầu: server giữ cờ `StarterPackBought` trong bản lưu. Mua xong thì nút đổi thành "Đã có". Nếu
người chơi vẫn trả tiền lần nữa (ví dụ mở 2 server cùng lúc), họ được bù `Config.StarterPack.DuplicatePearls`
ngọc thay cho cả gói.

## 2. Tạo Game Pass

1. Vào <https://create.roblox.com/dashboard/creations>, chọn game (experience).
2. Ở menu trái: **Monetization → Passes**, rồi bấm **Create a Pass**.
3. Tải ảnh icon lên (512×512, hình tròn sẽ bị cắt góc), nhập tên + mô tả (lấy theo bảng trên), rồi **Create Pass**.
4. Mở pass vừa tạo: **Sales** → bật **Item for Sale**, nhập giá Robux, rồi **Save Changes**.
5. Copy **Pass ID**: số trong URL hoặc dùng nút "Copy Asset ID" ở menu `⋯` của pass.
6. Dán vào `Config` (xem bảng), ví dụ:

   ```lua
   Config.GamePasses = {
   	...
   	BigBag = { Id = 123456789, Name = "Túi Cá Lớn", NameEn = "Big Fish Bag", BagMultiplier = 2 },
   ```

## 3. Tạo Developer Product

1. Trong Creator Dashboard, vào game: **Monetization → Developer Products**, rồi bấm **Create a Developer Product**.
2. Nhập tên, mô tả, icon và giá Robux, rồi **Create Developer Product**.
3. Copy **Product ID** trong danh sách (menu `⋯` → *Copy Asset ID*).
4. Dán vào `ProductId` tương ứng, ví dụ:

   ```lua
   Config.DeveloperProducts = {
   	{ ProductId = 1234567890, Pearls = 50, Name = "Túi Ngọc Nhỏ", NameEn = "Small Pearl Pouch" },
   ```

**Đừng xóa hay đổi ID** của sản phẩm đã bán. `ProcessReceipt` tìm sản phẩm theo ID. Nếu ID không còn trong
`Config`, giao dịch trả `NotProcessedYet`: Roblox sẽ gọi lại sau và người chơi chưa nhận được quà.

## 4. Thử mua trong Studio

1. **File → Game Settings → Security**: bật **Enable Studio Access to API Services** (cần cho DataStore).
   Game phải được publish ít nhất 1 lần.
2. Dán ID thật vào `Config`, rồi `rojo serve` / build lại và mở place.
3. Bấm **Play**, mở tiệm Ông Tư → tab **Robux**, bấm **Mua**. Studio hiện hộp thoại *test purchase*:
   **không trừ Robux thật**.
4. Kiểm tra:
   - có thông báo cảm ơn, ngọc / xu / Game Pass được cộng ngay, nút đổi thành **Đã có**;
   - thử dừng rồi Play lại: dữ liệu vẫn còn (đã lưu ngay khi mua).
5. Game Pass mua thử trong Studio chỉ có hiệu lực trong phiên đó: `UserOwnsGamePassAsync` không thấy
   giao dịch thử, nên Play lại thì mất. Muốn thử quyền lợi lâu dài, tự mua pass bằng tài khoản thật,
   vì chủ game mua pass của chính mình vẫn mất Robux.
6. Nếu chưa bật API Services, người chơi chơi bằng dữ liệu tạm và **mọi giao dịch trả `NotProcessedYet`**
   (không lưu được thì không giao quà). Đây là hành vi cố ý.

## 5. Cách server xử lý (để yên tâm)

- `MonetizationService.ProcessReceipt` cộng quà, ghi `PurchaseId` vào `Receipts`, rồi **lưu DataStore ngay**.
  Chỉ trả `PurchaseGranted` khi lưu thành công. Lưu lỗi thì hoàn tác và trả `NotProcessedYet`
  (Roblox tự gọi lại sau). Người chơi đã rời game thì cũng trả `NotProcessedYet`; lần sau họ vào game,
  Roblox gọi lại và họ nhận quà. Cùng một `PurchaseId` không bao giờ được cộng 2 lần.
- Game Pass được kiểm bằng `UserOwnsGamePassAsync` khi vào game (có cache). Khi mua giữa game,
  `PromptGamePassPurchaseFinished` cập nhật ngay. Quyền lợi nằm trong `Formulas.passPerks` và hiện ở
  derived stats: `XpMultiplier`, `FishBagCapacity`, `Luck`, `SellMultiplier`, `Vip`.
- `DataService` có khóa phiên (`SessionLock` = JobId + thời gian) để không nhân đồ khi đổi server.
  Khóa cũ hơn `Config.Data.SessionLockMinutes` (server sập) thì server mới được chiếm. Tải lỗi thì kick kèm
  thông báo, **không** ghi đè bằng dữ liệu mặc định.

## 6. Lưu ý chính sách Roblox

- Game Pass / Developer Product không được hứa vật phẩm "ngẫu nhiên" mà không ghi tỉ lệ. Các gói ở đây
  đều cố định nên không vướng luật này.
- Mô tả sản phẩm trên Dashboard phải đúng với quyền lợi trong game. Đổi `Config` thì sửa cả mô tả.
