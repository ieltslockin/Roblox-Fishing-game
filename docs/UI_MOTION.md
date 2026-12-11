# Hiệu ứng giao diện (Motion)

Module: `src/client/UI/Motion.luau`. UIKit đã nối sẵn, nên **mọi nút và cửa sổ tạo bằng UIKit tự có hiệu ứng**. Không cần gọi thêm gì.

## Có sẵn tự động

| Thành phần | Hiệu ứng |
|---|---|
| Nút (`UIKit.button`, `UIKit.iconButton`) | Ấn: co còn **0.92** (80 ms). Nhả: bật lại kiểu **Back-Out** (280 ms). Rê chuột: phóng **1.05**. Nút bị khóa (`UIKit.setEnabled(nút, false)`) thì **lắc** khi bấm. Có âm thanh `Click` và rung nhẹ trên điện thoại. |
| Cửa sổ (`UIKit.window`) | Mở: phóng từ 0.82 lên 1 kiểu **Back-Out 240 ms**, mờ dần hiện ra, nền tối mờ dần. Các phần tử con **hiện lần lượt** (cách nhau 35 ms, tối đa 10 phần tử). Đóng: thu nhỏ + mờ **150 ms**. |
| Tab (`UIKit.tabs`) | Tab vừa chọn nảy nhẹ, âm thanh `Tab`. |
| Thông báo (HUD Toast) | Nảy vào, tự mờ đi sau ~3 giây. |
| HUD | Xu / ngọc **đếm số chạy** khi thay đổi. Vật phẩm mới **bay vào** nút Kho đồ, cá mới bay vào nút Giỏ cá. Lên cấp: chữ lớn nảy + ảnh đại diện nảy. Điểm chỉ số chưa cộng: nút xanh **phập phồng**. |

## Hàm dùng tay

```lua
local Motion = require(UI.Motion)

Motion.pulse(gui, 1.2)                     -- nảy một nhịp
Motion.breathe(gui, 1.08, 1.2)             -- phập phồng liên tục, trả về hàm dừng
Motion.shake(gui, 8)                       -- lắc (báo lỗi)
Motion.fade(gui, true / false)             -- hiện / ẩn mờ dần (popup nhỏ, huy hiệu)
Motion.countTo(label, 100, 250, Util.formatNumber)  -- đếm số
Motion.flyTo(fromGui hoặc Vector2, toGui, function() return Icons.make("Coin") end, { Count = 5 })
Motion.toast(container, "chữ", màu)
Motion.sound("Coin")                       -- tên trong Theme.Sounds
Motion.haptic(0.3)                         -- rung nhẹ (điện thoại / tay cầm)
window:Stagger(container)                  -- cho phần tử con hiện lần lượt lại (sau khi vẽ lại lúc vừa mở)
```

## Âm thanh

Mở `src/client/UI/Theme.luau`, bảng `Sounds`. Dán số ID âm thanh Roblox vào từng mục: `Click`, `Open`, `Close`, `Pop`, `Coin`, `Success`, `Error`, `Tab`, `LevelUp`. Để `""` thì game im lặng (mặc định).

Muốn một nút dùng âm thanh khác thì đặt attribute: `nút:SetAttribute("Sound", "Coin")`. Muốn nút im lặng thì đặt `"None"`.

## Giảm chuyển động

Khi người chơi bật **Giảm chuyển động** trong cài đặt Roblox (`GuiService.ReducedMotionEnabled`), giao diện chỉ **mờ dần**: không nảy, không lắc, không bay, không rung.

## Tinh chỉnh

Các con số nằm ở đầu `Motion.luau`:

- `PressScale` (0.92)
- `HoverScale` (1.05)
- `OpenTime` (0.24 giây)
- `CloseTime` (0.15 giây)
- `StaggerStep` (0.035 giây)
- `StaggerMax` (10)

Nên giữ thời gian mở trong 200–260 ms và đóng trong 120–180 ms để giao diện có cảm giác nhanh và gọn.
