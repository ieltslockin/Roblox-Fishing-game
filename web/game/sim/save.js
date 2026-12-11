// Lưu tiến trình bằng localStorage + xuất / nhập file lưu.
// Có checksum để phát hiện file lưu bị sửa tay. ĐÂY CHỈ LÀ CHỐNG GIAN LẬN NHẸ: ai đọc được code trên trình duyệt
// vẫn tính lại được checksum. Bản Roblox mới là nơi dữ liệu được bảo vệ thật (lưu trên server Roblox).
(function (root) {
  "use strict";
  var G = root.TTCC;
  var S = (G.Save = {});
  S.KEY = "ttcc_save_v1";
  S.FORMAT = "thi-tran-cau-ca-save";
  var SALT = "TTCC|web-test|v1";

  // cyrb53: băm 53-bit nhanh, đủ để phát hiện sửa tay
  function hash(str, seed) {
    var h1 = 0xdeadbeef ^ seed, h2 = 0x41c6ce57 ^ seed;
    for (var i = 0; i < str.length; i++) {
      var ch = str.charCodeAt(i);
      h1 = Math.imul(h1 ^ ch, 2654435761);
      h2 = Math.imul(h2 ^ ch, 1597334677);
    }
    h1 = Math.imul(h1 ^ (h1 >>> 16), 2246822507) ^ Math.imul(h2 ^ (h2 >>> 13), 3266489909);
    h2 = Math.imul(h2 ^ (h2 >>> 16), 2246822507) ^ Math.imul(h1 ^ (h1 >>> 13), 3266489909);
    return (4294967296 * (2097151 & h2) + (h1 >>> 0)).toString(36);
  }
  S.checksum = function (text) { return hash(SALT + text, 7) + hash(text + SALT, 13); };

  S.pack = function (data) {
    var text = JSON.stringify(data);
    return { format: S.FORMAT, v: 1, savedAt: new Date().toISOString(), data: text, sum: S.checksum(text) };
  };
  // Trả về { ok, data?, error? } — error: "format" | "tampered"
  S.unpack = function (obj) {
    if (typeof obj === "string") {
      try { obj = JSON.parse(obj); } catch (e) { return { ok: false, error: "format" }; }
    }
    if (!obj || obj.format !== S.FORMAT || typeof obj.data !== "string") return { ok: false, error: "format" };
    if (S.checksum(obj.data) !== obj.sum) return { ok: false, error: "tampered" };
    try { return { ok: true, data: JSON.parse(obj.data) }; } catch (e) { return { ok: false, error: "format" }; }
  };

  function storage() {
    try { return root.localStorage || null; } catch (e) { return null; }
  }
  S.write = function (data) {
    var ls = storage();
    if (!ls) return false;
    try { ls.setItem(S.KEY, JSON.stringify(S.pack(data))); return true; } catch (e) { return false; }
  };
  S.read = function () {
    var ls = storage();
    if (!ls) return { ok: false, error: "none" };
    var raw;
    try { raw = ls.getItem(S.KEY); } catch (e) { raw = null; }
    if (!raw) return { ok: false, error: "none" };
    return S.unpack(raw);
  };
  S.clear = function () { var ls = storage(); if (ls) try { ls.removeItem(S.KEY); } catch (e) {} };
  S.exportText = function (data) { return JSON.stringify(S.pack(data), null, 1); };
})(typeof window !== "undefined" ? window : globalThis);
