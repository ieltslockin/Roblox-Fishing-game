// Thông tin bản quyền & tên miền chính thức của bản web.
// CHỦ GAME: sửa Owner (tên của bạn / nhóm) và OfficialHosts nếu đổi tên miền. web/tools/build.js đọc file này
// để ghi dòng bản quyền và file LICENSE vào bản đăng (web-dist/).
window.TTCC_BRAND = {
  Title: "Thị Trấn Câu Cá",
  Owner: "Chủ game Thị Trấn Câu Cá",
  Year: "2026",
  Version: "web-test",
  // Game chỉ chạy đầy đủ trên các tên miền này (và tên miền con, vd bản xem trước của Cloudflare Pages),
  // cộng với localhost / 127.0.0.1 / file:// để thử trên máy. Ở nơi khác sẽ hiện "bản chính thức tại …".
  OfficialUrl: "https://thitrancauca.pages.dev",
  OfficialHosts: ["thitrancauca.pages.dev", "thitrancauca-game.pages.dev", "thi-tran-cau-ca.pages.dev"],
};
