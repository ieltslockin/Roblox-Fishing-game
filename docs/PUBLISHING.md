# Phát hành game lên Roblox

Checklist từ lúc tạo game đến lúc mở công khai. Làm lần lượt từ trên xuống, xong bước nào thì đánh dấu bước đó.

> **Lưu ý:** Tên menu trên Creator Hub (create.roblox.com) thỉnh thoảng thay đổi. Nếu không thấy đúng tên nút như dưới đây, tìm mục có ý nghĩa tương tự hoặc xem tài liệu chính thức: https://create.roblox.com/docs/production/publishing
>
> **Không bao giờ** dán mật khẩu Roblox, cookie `.ROBLOSECURITY` hay API key vào chat, vào issue hay vào code.

---

## 1. Tạo experience và lấy Universe ID / Place ID

- [ ] Vào https://create.roblox.com → **Creations** → **Create Experience**.
- [ ] Đặt tên tạm, để **Private**.
- [ ] Lấy **Universe ID** (còn gọi là Experience ID): ở trang Creations, bấm **⋯** trên thẻ game → **Copy Universe ID**.
- [ ] Lấy **Place ID**: mở game → **Places** → bấm **⋯** của Start Place → **Copy Place ID**. (Cũng là con số trong link `roblox.com/games/<PlaceID>/...`.)

Hai số này không phải bí mật.

## 2. Xuất bản lần đầu

Chọn **một** trong hai cách:

**Cách A — từ Roblox Studio (khuyên dùng cho lần đầu):**
1. Trong thư mục repo: `rojo build -o game.rbxl`.
2. Mở `game.rbxl` bằng Roblox Studio.
3. **File → Publish to Roblox As...** → chọn game đã tạo ở bước 1 → chọn Start Place → **Overwrite**.

**Cách B — qua Open Cloud** (khi đã có place ở bước 1 và API key ở bước 4): xem mục 9.

## 3. Bật Studio Access to API Services (để thử DataStore trong Studio)

- [ ] Mở game trong Studio (**File → Open from Roblox**).
- [ ] **Home → Game Settings → Security**.
- [ ] Bật **Enable Studio Access to API Services** → **Save**.

Nếu không bật, khi bấm Play trong Studio dữ liệu người chơi sẽ không lưu được (game vẫn chạy trên server thật bình thường).

## 4. Tạo Open Cloud API key

- [ ] Creator Hub → **Open Cloud** (menu bên trái, mục dưới cùng) → **API Keys** → **Create API Key**.
- [ ] **Name**: `fishing-publish`.
- [ ] **Access Permissions** → chọn API System **universe-places** → **Add API System** → chọn **đúng game này** → tick quyền **Write**.
- [ ] **Security → Accepted IP Addresses**:
  - Nếu xuất bản bằng GitHub Actions: thêm `0.0.0.0/0` (máy chạy GitHub có IP thay đổi liên tục). Bù lại, chỉ cấp đúng quyền `universe-places: write` cho đúng 1 game.
  - Nếu chỉ xuất bản từ máy nhà có IP cố định: ghi đúng IP đó.
- [ ] **Expiration**: đặt ngày hết hạn (ví dụ 90 ngày) và ghi lịch đổi key.
- [ ] **Save & Generate Key** → **Copy Key to Clipboard**. Key chỉ hiện **một lần**. Chủ game tự dán thẳng vào GitHub secret `ROBLOX_API_KEY` (mục 10) hoặc biến môi trường trên máy khi chạy `scripts/publish.sh` (mục 9). Không dán vào chat, không ghi vào file nào trong repo.

Nếu lộ key: vào lại **API Keys**, bấm vào key → **Disable** hoặc **Regenerate**.

## 5. Tạo Game Pass VIP và Developer Products

Creator Hub → mở game → **Monetization**.

- [ ] **Passes** → **Create a Pass**: tên `Thẻ VIP Ngư Dân`, tải ảnh vuông → **Create Pass**. Bấm vào pass → **Sales** → bật **Item for Sale**, đặt giá Robux → **Save**. Copy **Pass ID**.
- [ ] **Developer Products** → **Create a Developer Product**, tạo 4 sản phẩm:

| Sản phẩm | Ghi chú | ID dán vào `src/shared/Config.luau` |
| --- | --- | --- |
| Game Pass `Thẻ VIP Ngư Dân` | Premium vĩnh viễn | `Config.Premium.VipGamePassId` |
| `Gói Tháng Ngư Dân` | +30 ngày Premium mỗi lần mua | `Config.Premium.MonthlyPassProductId` |
| `Túi Ngọc Nhỏ` | 50 ngọc trai | `Config.DeveloperProducts[1].ProductId` |
| `Rương Ngọc` | 300 ngọc trai | `Config.DeveloperProducts[2].ProductId` |
| `Kho Báu Đại Dương` | 1000 ngọc trai | `Config.DeveloperProducts[3].ProductId` |

- [ ] Gửi các ID cho phiên **phát hành** để dán vào `src/shared/Config.luau` (đúng thứ tự 50 / 300 / 1000 ngọc). Phiên phát hành chỉ sửa đúng các trường ID này, không động vào phần khác của `src/`.

ID = 0 nghĩa là sản phẩm bị ẩn khỏi cửa hàng trong game.

## 6. Mô tả, icon, thumbnail (Anh + Việt)

Creator Hub → game → **Configure → Basic Settings** (hoặc **Places → Configure Place**):

- [ ] **Name** và **Description** bằng tiếng Anh (ngôn ngữ nguồn, xem mục 8).
- [ ] **Icon**: ảnh vuông 512×512, không chữ nhỏ khó đọc.
- [ ] **Thumbnails**: 3–5 ảnh 1920×1080 (cảnh câu cá, giao tranh, thị trấn). Có thể thêm video.
- [ ] **Genre** phù hợp.
- [ ] Bản tiếng Việt của tên và mô tả: nhập ở **Localization** (mục 8) → ngôn ngữ **Vietnamese** → phần **Game Information**. Có thể tải icon/thumbnail riêng cho tiếng Việt ở đó.

Mẫu mô tả:

> **EN:** Fish, fight and grow stronger in a seaside town! Scatter groundbait, bait your hook and cast into the bubbles. Strong fish fight back — dodge, use skills and reel them in. Craft gear, train your stats and complete quests.
>
> **VI:** Câu cá, đánh nhau và mạnh lên ở thị trấn ven biển! Rải mồi nền, gắn mồi rồi thả câu vào bọt nước. Cá mạnh sẽ phản kháng — né đòn, tung kỹ năng và kéo chúng lên. Chế tạo đồ, rèn luyện chỉ số và làm nhiệm vụ.

## 7. Bảng câu hỏi độ tuổi (Maturity & Compliance Questionnaire)

- [ ] Creator Hub → game → **Audience → Maturity & Compliance** (có thể tên là **Questionnaire**) → **Start Questionnaire**.
- [ ] Trả lời trung thực. Game có **giao tranh với cá** (bạo lực nhẹ, không máu, không vũ khí thật) — chọn mức tương ứng với "bạo lực nhẹ / hoạt hình".
- [ ] Có **mua bằng Robux** (Game Pass, Developer Products): khai báo nếu được hỏi về mua hàng/vật phẩm trả phí. Game **không** có hộp quà ngẫu nhiên trả tiền (loot box).
- [ ] **Submit**. Chưa làm bước này thì game không mở công khai được.

## 8. Localization (tiếng Anh + tiếng Việt)

Game có hệ dịch riêng (`shared/Locale.luau`, `shared/Lang/*`), nên **phải tắt dịch tự động** của Roblox để không bị dịch đè hai lần.

Creator Hub → game → **Localization**:

- [ ] **Source Language** (ngôn ngữ nguồn): **English**.
- [ ] **Add Languages** → thêm **Vietnamese**.
- [ ] Phần **Settings**:
  - Tắt **Automatic Text Capture (ATC)** — để Roblox không thu thập chữ trong game.
  - Tắt **Use Translated Content** cho phần chữ trong game (hoặc tắt **Automatic Translation** nếu có mục này).
  - Giữ bật bản dịch cho **tên/mô tả game** (Game Information) để trang game hiện tiếng Việt.

## 9. Xuất bản tự động (scripts/publish.sh)

Script build bằng Rojo rồi gọi Open Cloud Place Publishing API:

```
POST https://apis.roblox.com/universes/v1/{UNIVERSE_ID}/places/{PLACE_ID}/versions?versionType=Published
x-api-key: <key>
Content-Type: application/octet-stream   (.rbxl)  |  application/xml  (.rbxlx)
```

Chạy trên máy của bạn (Linux/macOS/Git Bash):

```bash
export UNIVERSE_ID=1234567890
export PLACE_ID=9876543210
read -rs ROBLOX_API_KEY && export ROBLOX_API_KEY   # dán key rồi Enter, không hiện ra màn hình
bash scripts/publish.sh
```

> **Quan trọng:** mỗi lần xuất bản sẽ **thay toàn bộ place** bằng bản `rojo build`. Thứ gì làm tay trong Studio (map, model, cài đặt Workspace/Lighting) mà không nằm trong project Rojo sẽ **bị mất**. Muốn giữ thì đưa vào repo (ví dụ `assets/*.rbxm` khai báo trong `default.project.json`).

Tùy chọn: `VERSION_TYPE=Saved` (chỉ lưu bản, chưa cho người chơi thấy), `DRY_RUN=1` (chỉ build), `OUTPUT=game.rbxlx`.

Lỗi thường gặp: **401** sai key / IP không được phép · **403** key thiếu quyền `universe-places:write` cho game này · **404** sai Universe/Place ID · **409** place đang bị khóa (đóng Team Create) · **429** gọi quá nhiều, đợi rồi thử lại.

## 10. GitHub Actions (.github/workflows/publish.yml)

Workflow chạy khi bấm tay (**Run workflow**) hoặc khi đẩy tag `v*` (ví dụ `v0.1.0`). Nó build từ `main`, chạy lint + test + build, rồi xuất bản.

> GitHub chỉ hiện nút **Run workflow** khi file workflow đã nằm trên nhánh mặc định (`main`). Workflow đã có trên `main` từ commit f75ef68.

Thêm secret và biến:

1. GitHub → repo → **Settings** → **Secrets and variables** → **Actions**.
2. Tab **Secrets** → **New repository secret** → Name: `ROBLOX_API_KEY`, Secret: dán key → **Add secret**.
3. Tab **Variables** → **New repository variable** → `UNIVERSE_ID` = số Universe ID. Lặp lại cho `PLACE_ID`.

Chạy:

- Bấm tay: tab **Actions** → **Publish to Roblox** → **Run workflow** → chọn `Published` hoặc `Saved`.
- Bằng tag (tag phải nằm trên `main`): `git tag v0.1.0 && git push origin v0.1.0`.

## 11. Private → Public

- [ ] **Thử với bạn bè trước:** để game **Private**, vào **Collaborators** (hoặc **Access**/**Permissions**) thêm bạn bè, hoặc bật **Friends** nếu có tùy chọn. Chơi cùng nhau ít nhất 1 buổi: câu cá, giao tranh, mua thử Developer Product (Roblox có thể cho mua thử trong Studio mà không mất Robux), thoát vào lại để kiểm tra dữ liệu còn.
- [ ] **Configure → Basic Settings → Devices**: tick **Computer, Phone, Tablet** (thêm **Console** chỉ khi đã thử bằng tay cầm).
- [ ] Đã xong bảng câu hỏi độ tuổi (mục 7).
- [ ] Chuyển **Privacy** (hoặc nút **Public/Private** trên trang Overview) sang **Public** → **Save**.

---

## Checklist trước mỗi lần phát hành

Chạy: `bash scripts/preflight.sh` (thêm `STRICT=1` để coi cảnh báo là lỗi).

- [ ] `selene src` sạch.
- [ ] `stylua --check src` sạch.
- [ ] `lune run tests/run` đạt hết.
- [ ] `rojo build` thành công.
- [ ] Đã điền ID sản phẩm: `Config.Premium.VipGamePassId`, `Config.Premium.MonthlyPassProductId`, cả 3 `Config.DeveloperProducts[i].ProductId` (khác 0).
- [ ] Nhánh `graphics` đã merge vào `main` — **chủ game quyết định**, không ai tự merge.
- [ ] `Config.DataStoreName` (`FishingGame_PlayerData_v1`): **không đổi** sau khi đã mở công khai, đổi là mất dữ liệu người chơi.
- [ ] `Config.World.BuildPlaceholderMap`: `true` = server tự dựng map mẫu khi Workspace chưa có Model `Map`. Giữ `true` nếu map được dựng bằng code; đổi `false` khi đã có map thật đặt sẵn trong place.
- [ ] Đã thử trong Studio (Play + Start Server 2 người) ít nhất một lần.
