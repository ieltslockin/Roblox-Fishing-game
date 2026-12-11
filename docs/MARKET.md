# Chợ Ngọc (chợ người chơi)

Người chơi đăng bán vật phẩm cho nhau, trả bằng **ngọc trai** (tiền cứng).

- Ngọc trai **chỉ có khi mua bằng Robux** (`MonetizationService`). Test `ngọc trai chỉ có khi nạp Robux` chặn mọi nguồn ngọc khác.
- Chợ **chỉ chuyển** ngọc từ người mua sang người bán và **đốt** một phần làm thuế (mặc định 5%). Tổng ngọc trong game không bao giờ tăng vì chợ (test `tests/market.luau` kiểm tổng ngọc và tổng vật phẩm sau mỗi giao dịch).

| Phần | File |
| --- | --- |
| Server | `src/server/Services/MarketService.luau` |
| Luật chung (thuế, đồ được bán) | `src/shared/MarketRules.luau` |
| Cấu hình | `Config.Market` trong `src/shared/Config.luau` |
| Giao diện | `src/client/Controllers/MarketController.luau` (dùng lại thẻ của `ShopController`) |
| Chữ (vi / en) | `src/shared/Lang/Market.luau` |
| Test | `tests/market.luau` (DataStore / MemoryStore / MessagingService giả, nhiều server) |

## Người chơi dùng thế nào

Mở chợ bằng nút **ngọc trai** dưới thẻ người chơi (cạnh ⚙ và 🎁), hoặc tới **Quầy Chợ Ngọc** (xe hàng bên phố ven biển) rồi bấm F.

- **Mua**: lưới tin đang bán. Có lọc theo loại, bậc, khoảng giá, cách xếp và phân trang. Muốn mua thì bấm nút giá **hai lần**: lần đầu nút đổi thành "Chắc chưa?", lần hai mới mua.
- **Bán**: chọn đồ trong túi, rồi chỉnh số lượng và giá (cho cả tin). Bảng hiện thuế và số ngọc thực nhận.
- **Tin của tôi**: tin đang bán (còn bao lâu, nút Hủy), tin hết hạn (nút Nhận lại) và lịch sử (đã bán / đã mua / đã trả đồ).
- Nút **Nạp ngọc** mở tab Robux của tiệm Ông Tư.

## Cách hoạt động

### Lưu trữ

| Nơi | Khóa | Vai trò |
| --- | --- | --- |
| DataStore `<StorePrefix>Listings` | `L_<id>` | Bản ghi tin đăng. Đây là **sổ giao dịch**: nguồn sự thật, giữ lại sau khi bán để tra cứu |
| MemoryStore SortedMap `<StorePrefix>Index` | `<id>`, sortKey = giá | Chỉ mục để duyệt nhanh, có TTL bằng hạn tin. Mất hoặc cũ cũng không sao |
| DataStore `<StorePrefix>Mail` | `M_<UserId>` | Hộp thư của người bán: `{ [id] = số ngọc nhận }` |
| MessagingService | `Config.Market.MessageTopic` | Báo cho server đang có người bán để nhận tiền ngay |
| Bản lưu người chơi (`DataService`, có khóa phiên) | `data.Market` | `Listings` (đồ đang ký quỹ), `Buying` (ngọc đã trừ nhưng chưa chốt), `History` |

Trạng thái của một tin chỉ đi một chiều: `Active` → `Sold` / `Cancelled` / `Expired`. `Void` nghĩa là tin chưa từng được ghi. Mọi lần đổi trạng thái đều qua `UpdateAsync`. Khi có lần ghi khác chen ngang, DataStore tự chạy lại hàm biến đổi trên giá trị mới, nên đây là phép đổi nguyên tử có kiểm tra phiên bản.

### Đăng bán

1. Server kiểm tra luật (`MarketRules.checkListing`): đồ có tồn tại và được phép bán, đủ số lượng, giá và số lượng nằm trong giới hạn, chưa vượt số tin tối đa.
2. **Ký quỹ**: trừ đồ khỏi túi, ghi tin `Pending` vào `data.Market.Listings`, rồi **lưu bản lưu ngay**.
3. Ghi tin `Active` lên sổ. Chỉ ghi khi khóa còn trống, và từ chối nếu khóa đã bị đánh `Void`.
4. Thêm tin vào chỉ mục MemoryStore.

Nếu bước 3 lỗi, tin vẫn ở trạng thái `Pending`. Sau 2 phút, lần quét kế tiếp sẽ đánh `Void` lên sổ (nếu sổ chưa có tin) rồi trả đồ. Vì bước 3 từ chối khóa đã `Void`, một lần ghi đến muộn không thể đăng lại tin đó.

### Mua

1. Kiểm tra người mua đủ ngọc và không mua tin của chính mình.
2. **Ký quỹ ngọc**: trừ ngọc, ghi `data.Market.Buying[txId]`, rồi **lưu bản lưu ngay**.
3. Gọi `UpdateAsync` trên sổ. Chỉ khi tin còn `Active`, chưa hết hạn, không phải của người mua, đúng giá và lần mua chưa quá 60 giây thì mới đổi thành `Sold` (ghi kèm `Buyer`, `Tx`, `Tax`, `Payout`).
4. Thành công thì cộng đồ cho người mua và lưu. Thất bại (đã bán, đã hủy, hết hạn, đổi giá) thì **hoàn đúng số ngọc** vừa trừ.
5. Báo người bán:
   - người bán ở cùng server thì chốt ngay;
   - nếu không, ghi hộp thư (`UpdateAsync` theo UserId) rồi gửi MessagingService. Server nào đang có người bán sẽ chốt ngay; người bán offline thì nhận khi vào lại.

Hai người mua cùng lúc: các lần `UpdateAsync` được xếp hàng, nên chỉ người đầu tiên thấy `Active`. Người sau thấy `Sold` và được hoàn ngọc (test `hai người mua cùng lúc`).

Nếu kết quả không rõ (lỗi mạng, mất phản hồi):

- `UpdateAsync` được thử lại. Nếu sổ đã ghi `Tx` của chính lần mua này thì tính là đã mua.
- Nếu đọc lại sổ cũng lỗi, lần mua dở được giữ trong `Buying`. Sau 2 phút server đối chiếu: sổ có `Tx` của lần mua này thì giao đồ, không có thì hoàn ngọc. Vì sổ từ chối lần mua quá 60 giây, một lần ghi đến muộn không thể đến sau khi đã hoàn ngọc.

### Chốt tin của người bán

Server của người bán đọc sổ và xử lý:

- tin `Sold`: cộng `Payout` (giá trừ thuế);
- tin `Cancelled`, `Expired` hoặc `Void`: trả đồ.

Trong cùng một bước (không có lần chờ nào xen giữa), server xóa tin khỏi `data.Market.Listings`, rồi lưu. Tin chỉ nằm trong bản lưu của đúng người bán, và khóa phiên bảo đảm chỉ một server sửa bản lưu đó. Vì vậy dù chốt nhiều lần (tin nhắn, hộp thư, lần quét, nút Làm mới), tiền chỉ được cộng **một lần**.

Server chốt tin vào những lúc sau:

- khi người chơi vào game: đọc hộp thư, xử lý tin hết hạn và tin `Pending`, đối chiếu các lần mua dở;
- khi nhận tin nhắn MessagingService;
- mỗi `SweepInterval` giây, với tin đã hết hạn (biết qua giờ, không cần đọc sổ);
- khi người chơi mở tab **Tin của tôi** hoặc bấm **Làm mới**: quét toàn bộ, tối đa 1 lần mỗi 10 giây.

Hủy tin: đổi `Active` → `Cancelled` nguyên tử, rồi chốt để trả đồ. Nếu người mua đã chen vào trước thì tin là `Sold`, và người bán nhận ngọc thay vì đồ.

### Khóa phiên và rời game giữa chừng

MarketService chỉ sửa bản lưu khi `DataService` còn giữ khóa phiên (`CanSave`, chưa `Released`). Sau mỗi lần chờ API, server kiểm tra lại profile còn đúng không. Nếu người chơi đã rời game thì không sửa gì: bản lưu lúc rời game vẫn còn tin `Pending` hoặc lần mua dở, và lần vào sau sẽ tự đối chiếu với sổ.

Trong Studio chưa bật API Services, dữ liệu không được lưu (`CanSave = false`) nên chợ hiện "Chợ cần lưu dữ liệu".

## Cấu hình (`Config.Market`)

| Khóa | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `Enabled` | `true` | Tắt nhanh chợ |
| `StorePrefix` | `FishingGame_Market_v1_` | Tiền tố tên DataStore / MemoryStore. Đổi thì chợ bắt đầu lại từ đầu |
| `MessageTopic` | `FishingGameMarket` | Chủ đề MessagingService |
| `TaxRate`, `MinTax` | `0.05`, `1` | Thuế đốt bớt, làm tròn lên, ít nhất `MinTax` |
| `MinPrice`, `MaxPrice` | `2`, `100000` | Giá cho cả tin (ngọc) |
| `MaxCount` | `999` | Số lượng tối đa trong một tin |
| `MaxListings` | `8` | Số tin đang mở tối đa mỗi người |
| `DurationHours` | `48` | Sau chừng này giờ tin hết hạn và đồ được trả về |
| `BlockedItems` | `Rod_1`, `Hook_1`, `Armor_1` | Đồ khởi đầu miễn phí, không được bán |
| `BlockedTypes` | `Quest` | Loại vật phẩm không được bán (vật phẩm nhiệm vụ). Vật phẩm có `NoTrade = true` cũng bị chặn |
| `PageSize` | `12` | Số tin mỗi trang ở tab Mua |
| `IndexRefresh` | `15` | Số giây giữa 2 lần một server đọc lại chỉ mục |
| `IndexPageSize`, `IndexMaxPages` | `200`, `3` | Mỗi lần làm mới đọc tối đa 600 tin rẻ nhất |
| `SweepInterval` | `60` | Số giây giữa 2 lần quét tin hết hạn / lần mua dở |
| `HistorySize` | `30` | Số dòng lịch sử giữ lại |

Ngoài ra, đồ **đang đeo** luôn phải giữ lại 1 cái, và cần câu đang gãy không bán được.

Remote mới (qua `Net.onServerEvent`, nên đều đi qua `RateLimit` và `Guard.safeArgs`):

- `MarketBrowse` (3/giây, tối đa 6 tham số)
- `MarketPost` (1/giây)
- `MarketBuy` (2/giây)
- `MarketCancel` (2/giây)
- `MarketClaim` (1/giây)

Handler tự kiểm tiếp bằng `Guard.integer` / `Guard.lookup` (từ chối NaN, ±vô cực, số âm, số lẻ, id lạ hoặc quá dài). Server trả kết quả về qua remote `Market` (`"Browse"`) và qua thông báo `Notify`.

## Hạn mức (quota) của Roblox

Số liệu dưới đây lấy theo tài liệu Roblox. Kiểm lại trên Creator Hub vì Roblox có thể đổi.

**MemoryStore** (tính cho cả trải nghiệm):

- Yêu cầu: khoảng **1000 + 100 × số người đang chơi** mỗi phút. Mỗi server chỉ đọc chỉ mục tối đa 3 lần (`GetRangeAsync`) mỗi 15 giây, tức khoảng 12 lần/phút/server. Mỗi lần đăng, mua hoặc hủy thêm 1 lần `SetAsync` hoặc `RemoveAsync`. Mức này còn xa giới hạn.
- Dung lượng: khoảng **64 KB + 1 KB × số người đang chơi**. Mỗi tin trong chỉ mục khoảng 150–200 byte, nên 1000 tin chiếm khoảng 200 KB. Khi ít người chơi, đây là **giới hạn dễ chạm nhất**: nếu hết dung lượng, `SetAsync` lỗi và tin không hiện ở tab Mua (tin vẫn nằm trên sổ, vẫn hết hạn và trả đồ đúng). Muốn có nhiều tin hơn thì giảm `MaxListings` / `DurationHours` hoặc rút gọn `summary()` trong MarketService.
- `GetRangeAsync` trả tối đa 200 phần tử mỗi lần. Tab Mua chỉ thấy tối đa `IndexPageSize × IndexMaxPages` tin rẻ nhất (cũng đã lọc theo giá).

**DataStore**:

- Mỗi giao dịch tốn vài lần ghi: lưu bản lưu người mua 2 lần, sổ 1 lần, hộp thư 1 lần, rồi người bán lưu 1 lần. Ngân sách ghi mỗi server là 60 + 10 × số người chơi mỗi phút. Rate limit của remote (đăng 1/giây, mua 2/giây, và mỗi người chỉ một giao dịch cùng lúc) giữ mức dùng thấp.
- Khi vào game, server đọc hộp thư 1 lần, cộng `GetAsync` cho các tin đã hết hạn.

**MessagingService**: mỗi lần bán cho người bán ở server khác (hoặc offline) gửi 1 tin, tức khoảng 150 + 60 × số người chơi tin mỗi phút cho mỗi server. Rất dư.

## Rủi ro và giới hạn đã biết

- **Chỉ mục trễ tối đa ~15 giây**: tin vừa bán có thể còn hiện ở server khác. Khi bấm mua, sổ sẽ từ chối và người mua được hoàn ngọc ngay.
- **Server sập giữa chừng**: không mất và không nhân đồ / ngọc, vì bản lưu được ghi trước khi chạm vào sổ. Đồ hoặc ngọc có thể bị "treo" tới khi người chơi vào lại (sau 2 phút chờ đối chiếu). Nếu việc lưu cuối cùng của chính `DataService` thất bại (rất hiếm), người chơi có thể bị lùi về bản lưu trước đó. Đây là rủi ro sẵn có của DataService, không riêng chợ.
- **Hộp thư đầy (50 dòng)** hoặc ghi hộp thư lỗi: người bán vẫn nhận tiền khi tin hết hạn, khi mở **Tin của tôi**, hoặc khi bấm **Làm mới** (server đọc thẳng sổ).
- **Sổ giao dịch giữ lại mãi** (một khóa mỗi tin, vài trăm byte). Nếu cần dọn, chạy một việc riêng xóa các tin `Sold` / `Cancelled` / `Expired` / `Void` cũ hơn vài tháng. Đừng xóa tin còn nằm trong bản lưu của ai đó.
- **Thao túng giá / rửa ngọc** giữa hai tài khoản: chợ không chặn được. Thuế 5% làm việc này tốn kém. Có thể nâng `MinPrice` hoặc thêm điều kiện cấp tối thiểu nếu cần.
- **Trao đổi đồ mua bằng xu lấy ngọc** là cố ý (xu → đồ → ngọc của người khác). Ngọc vẫn không sinh thêm.
- Đổi `StorePrefix` sẽ mất mọi tin đang bán. Đồ ký quỹ vẫn nằm trong bản lưu của người bán: lần quét sau thấy sổ không có tin, đánh `Void` rồi trả đồ.

## Thử trong Studio

1. Publish place, rồi vào **Game Settings → Security → Enable Studio Access to API Services** (DataStore và MemoryStore cần bật cái này).
2. Dùng **Test → Clients and Servers** với 2–3 người chơi. Dùng bảng thử của chủ game để thêm đồ. Ngọc thì mua gói ngọc thử (Studio không trừ Robux thật) hoặc sửa tạm `data.Pearls` trong bảng thử.
3. Các việc cần thử:
   - người A đăng bán rồi người B mua: B có đồ, A nhận ngọc trừ thuế, cả hai có thông báo;
   - A hủy tin, đồ về túi;
   - đặt tạm `DurationHours = 0.01` để thử tin hết hạn và nút **Nhận lại**;
   - A rời game rồi B mua; A vào lại thì nhận ngọc (hộp thư);
   - hai người cùng bấm mua một tin: chỉ một người được, người kia được hoàn ngọc.
4. MessagingService giữa các server chỉ chạy thật khi game đã publish và có nhiều server (Studio "Team Test" dùng một server). Khi đó người bán vẫn nhận tiền nhờ hộp thư và lần quét.
