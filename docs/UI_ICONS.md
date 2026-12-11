# Biểu tượng giao diện (UI Icons)

## 1. Hai ảnh atlas là gì?

Toàn bộ biểu tượng của game được gom vào **2 ảnh lớn** (gọi là "atlas"). Mỗi ảnh 1024 x 1024 px, chia 8 cột x 8 hàng = 64 ô, mỗi ô 128 px.

| Ảnh | Nội dung | Thứ tự ô lấy từ |
|---|---|---|
| `ui-assets/icons_atlas.png` | Biểu tượng nút và giao diện (Cá, Túi, Cửa hàng, Xu, Ngọc trai, Đóng, ...). Màu trắng, viền đậm, đặt trên huy hiệu tròn có màu. | `Icons.Names` trong `src/client/UI/Icons.luau` |
| `ui-assets/items_atlas.png` | Biểu tượng vật phẩm có màu đầy đủ: Cần câu, Lưỡi câu, Mồi, Mồi xả, Nguyên liệu (bậc 1 đến 10), Giáp, Bùa, Bình thuốc, ... | `ItemIcons.Names` trong `src/client/UI/ItemIcons.luau` |

Bậc càng cao thì biểu tượng càng đẹp (màu theo độ hiếm, bậc 8 đến 10 có ánh sáng và lấp lánh).

Hai ảnh `ui-assets/preview_icons.png` và `ui-assets/preview_items.png` chỉ để **xem thử** (có ghi tên dưới mỗi ô). **Không** tải hai ảnh preview này lên Roblox.

## 2. Tạo lại ảnh (khi cần)

Ảnh được vẽ hoàn toàn bằng code, không dùng ảnh của ai khác.

1. Cài Python 3, sau đó cài thư viện vẽ (chỉ làm 1 lần):
   ```
   pip install pillow
   ```
2. Mở cửa sổ lệnh tại thư mục gốc của dự án và chạy:
   ```
   python3 ui-assets/generate_icons.py
   ```
3. Bốn file trong `ui-assets/` sẽ được ghi đè. Mở 2 file preview để kiểm tra.

## 3. Tải ảnh lên Roblox

Làm việc này cho **từng** ảnh `icons_atlas.png` và `items_atlas.png`.

**Cách A: trong Roblox Studio (khuyên dùng)**
1. Mở game trong Studio.
2. Vào **View → Asset Manager**.
3. Bấm **Bulk Import**, chọn file PNG.
4. Sau khi tải xong, ảnh nằm trong mục **Images**. Nhấn chuột phải vào ảnh → **Copy Asset ID**.
5. Bạn sẽ có dạng `rbxassetid://1234567890`. Chỉ cần lấy **phần số**.

**Cách B: trên Creator Hub (trang web)**
1. Vào create.roblox.com → **Creations / Development Items** → **Decals** → **Upload**.
2. Chọn file PNG và tải lên.
3. Lưu ý quan trọng: **ID của Decal KHÁC với ID của Image**. Game cần **ID của Image**.
   Để lấy ID của Image: trong Studio, chèn decal đó vào một khối (Toolbox → My Decals → bấm vào), chọn đối tượng Decal mới, xem thuộc tính **Texture**: con số trong `rbxassetid://...` ở đó mới là **ID của Image**. Hoặc dùng Asset Manager → Images → chuột phải → **Copy Asset ID**.

**Kiểm duyệt:** Roblox cần vài phút để duyệt ảnh. Trong lúc chờ, ảnh có thể hiện **trống / ô xám**. Đợi một lúc rồi thử lại.

## 4. Dán ID vào game

1. Mở `src/client/UI/Icons.luau`, tìm dòng:
   ```
   Icons.AtlasId = 0
   ```
   Thay `0` bằng số ID của **icons_atlas.png**, ví dụ `Icons.AtlasId = 1234567890`.
2. Mở `src/client/UI/ItemIcons.luau`, tìm dòng:
   ```
   ItemIcons.AtlasId = 0
   ```
   Thay `0` bằng số ID của **items_atlas.png**.
3. Lưu file, đồng bộ vào Studio rồi chạy thử.

Khi ID còn là `0` thì game tự dùng **emoji** thay cho biểu tượng, nên game vẫn chơi được bình thường.

## 5. Thêm biểu tượng mới

1. Thêm tên mới vào **CUỐI** danh sách (`Icons.Names` hoặc `ItemIcons.Names`). **Không** chèn vào giữa, vì sẽ làm lệch các ô đã có.
2. Nhờ lập trình viên thêm hàm vẽ cho tên đó trong `ui-assets/generate_icons.py` (nếu thiếu, script sẽ báo lỗi và dừng).
3. Chạy lại `python3 ui-assets/generate_icons.py`.
4. Tải ảnh mới lên Roblox (mục 3) và **cập nhật lại ID** (mục 4). Ảnh mới có ID mới.

Lưu ý: mỗi atlas chỉ có **64 ô**. Tên thứ 65 trở đi sẽ không có hình (script in ra thông báo bỏ qua), game hiển thị emoji cho các tên đó.

---

**English summary:** `generate_icons.py` procedurally draws two 1024x1024 atlases (8x8 cells of 128 px). Cell order is parsed from `Icons.Names` (`Icons.luau`) and `ItemIcons.Names` (`ItemIcons.luau`); names beyond 64 are skipped (emoji only). Upload each PNG as an Image (not Decal ID), paste the image asset id into `Icons.AtlasId` / `ItemIcons.AtlasId`. With id 0 the game falls back to emoji.
