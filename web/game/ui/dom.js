// Trợ giúp DOM nhỏ gọn: h(), thông báo nổi (toast), hộp thoại.
(function (root) {
  "use strict";
  var G = root.TTCC;
  var I = G.I18n;
  var UI = (G.UI = G.UI || {});

  // h("div.card.sel", {onclick: fn, title: ".."}, [con...])
  UI.h = function (tag, attrs, children) {
    var parts = tag.split(".");
    var el = document.createElement(parts[0] || "div");
    if (parts.length > 1) el.className = parts.slice(1).join(" ");
    if (attrs && (typeof attrs !== "object" || Array.isArray(attrs) || attrs.nodeType)) { children = attrs; attrs = null; }
    if (attrs) {
      Object.keys(attrs).forEach(function (k) {
        var v = attrs[k];
        if (v === undefined || v === null || v === false) return;
        if (k.indexOf("on") === 0) el.addEventListener(k.slice(2), v);
        else if (k === "style") el.style.cssText = v;
        else if (k === "html") el.innerHTML = v;
        else if (k === "disabled") el.disabled = !!v;
        else el.setAttribute(k, v === true ? "" : v);
      });
    }
    UI.append(el, children);
    return el;
  };
  UI.append = function (el, children) {
    if (children === undefined || children === null || children === false) return;
    if (!Array.isArray(children)) children = [children];
    children.forEach(function (c) {
      if (c === undefined || c === null || c === false) return;
      if (Array.isArray(c)) UI.append(el, c);
      else el.appendChild(c.nodeType ? c : document.createTextNode(String(c)));
    });
  };
  UI.$ = function (id) { return document.getElementById(id); };
  UI.clear = function (el) { while (el.firstChild) el.removeChild(el.firstChild); return el; };
  UI.bar = function (cls, value, max, label) {
    var pct = max > 0 ? Math.max(0, Math.min(100, (value / max) * 100)) : 0;
    return UI.h("div.bar." + cls, [UI.h("i", { style: "width:" + pct + "%" }), UI.h("b", label || "")]);
  };
  UI.setBar = function (el, value, max, label) {
    var pct = max > 0 ? Math.max(0, Math.min(100, (value / max) * 100)) : 0;
    el.firstChild.style.width = pct + "%";
    if (label !== undefined && el.lastChild.textContent !== label) el.lastChild.textContent = label;
  };
  UI.rarityTag = function (tier) {
    var r = G.rarity(tier);
    return UI.h("span.rar", { style: "background:" + r.Color }, I.N(r));
  };

  // ===== Thông báo =====
  var recent = [];
  UI.recentToasts = recent;
  UI.toast = function (text, kind) {
    var box = UI.$("toasts");
    if (!box || !text) return;
    recent.push(new Date().toISOString().slice(11, 19) + " " + text);
    if (recent.length > 25) recent.shift();
    var t = UI.h("div.toast." + (kind || "Info"), text);
    box.appendChild(t);
    while (box.children.length > 3) box.removeChild(box.firstChild);
    setTimeout(function () { t.classList.add("out"); }, 2600);
    setTimeout(function () { if (t.parentNode) t.parentNode.removeChild(t); }, 3100);
  };

  // ===== Hộp thoại =====
  UI.modal = function (content, opts) {
    var m = UI.$("modal");
    UI.clear(m);
    m.hidden = false;
    var box = UI.h("div.mbox", content);
    m.appendChild(box);
    m.onclick = function (e) { if (e.target === m && !(opts && opts.sticky)) UI.closeModal(); };
    return box;
  };
  UI.closeModal = function () { var m = UI.$("modal"); m.hidden = true; UI.clear(m); };
  UI.modalOpen = function () { return !UI.$("modal").hidden; };
})(typeof window !== "undefined" ? window : globalThis);
