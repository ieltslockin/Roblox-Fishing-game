// Vẽ cây GUI Roblox (JSON do snapshot.luau ghi) thành HTML để chụp ảnh.
// Tính vị trí theo UDim2 + AnchorPoint, UIPadding, UIListLayout, UIGridLayout, AutomaticSize, TextScaled,
// UIScale, UIAspectRatioConstraint, UISizeConstraint, UITextSizeConstraint; vẽ UICorner, UIStroke, UIGradient.
// Đồng thời dò lỗi: chữ tràn, chữ quá nhỏ, vượt màn hình, nút quá nhỏ (điện thoại), tương phản kém.
/* eslint-disable no-var */
(function () {
	"use strict";

	var GUI_CLASSES = {
		Frame: 1,
		TextLabel: 1,
		TextButton: 1,
		TextBox: 1,
		ImageLabel: 1,
		ImageButton: 1,
		ScrollingFrame: 1,
		CanvasGroup: 1,
		ViewportFrame: 1,
		VideoFrame: 1,
	};
	var TEXT_CLASSES = { TextLabel: 1, TextButton: 1, TextBox: 1 };
	var BUTTON_CLASSES = { TextButton: 1, ImageButton: 1 };

	// Phông Roblox -> phông web gần giống
	function fontOf(p) {
		var family = "Montserrat";
		var weight = 400;
		var style = "normal";
		var name = p.Font;
		if (p.FontFace && p.FontFace.family) {
			var fam = p.FontFace.family;
			var m = /families\/([A-Za-z0-9]+)\.json/.exec(fam);
			name = m ? m[1] : fam;
			weight =
				{
					Thin: 100,
					ExtraLight: 200,
					Light: 300,
					Regular: 400,
					Medium: 500,
					SemiBold: 600,
					Bold: 700,
					ExtraBold: 800,
					Heavy: 900,
				}[p.FontFace.weight] || 400;
			style = p.FontFace.style === "Italic" ? "italic" : "normal";
		}
		var map = {
			Gotham: ["Montserrat", 400],
			GothamMedium: ["Montserrat", 500],
			GothamBold: ["Montserrat", 700],
			GothamBlack: ["Montserrat", 900],
			GothamSemibold: ["Montserrat", 600],
			GothamSSm: ["Montserrat", null],
			FredokaOne: ["Fredoka", 600],
			Fredoka: ["Fredoka", null],
			LuckiestGuy: ["Luckiest Guy", 400],
			Bangers: ["Bangers", 400],
			SourceSans: ["Source Sans 3", 400],
			SourceSansBold: ["Source Sans 3", 700],
			SourceSansSemibold: ["Source Sans 3", 600],
			SourceSansPro: ["Source Sans 3", null],
			BuilderSans: ["Nunito Sans", null],
			BuilderSansBold: ["Nunito Sans", 700],
			BuilderSansExtraBold: ["Nunito Sans", 800],
			Nunito: ["Nunito", null],
			Cartoon: ["Comic Neue", 700],
			Arial: ["Arial", 400],
			ArialBold: ["Arial", 700],
			Legacy: ["Arial", 400],
			Roboto: ["Roboto", null],
			Montserrat: ["Montserrat", null],
			Oswald: ["Oswald", null],
			PermanentMarker: ["Permanent Marker", 400],
			Ubuntu: ["Ubuntu", null],
			Jura: ["Jura", null],
		};
		var hit = map[name];
		if (hit) {
			family = hit[0];
			if (hit[1] !== null) weight = hit[1];
		}
		return { family: family, weight: weight, style: style, name: name };
	}

	function cssFont(f, size) {
		return f.style + " " + f.weight + " " + size + 'px "' + f.family + '", "Noto Color Emoji", sans-serif';
	}

	var canvas = document.createElement("canvas");
	var ctx2d = canvas.getContext("2d");
	var measureCache = {};
	function textWidth(text, f, size) {
		var key = f.family + f.weight + f.style + size + "|" + text;
		var hit = measureCache[key];
		if (hit !== undefined) return hit;
		ctx2d.font = cssFont(f, size);
		var w = ctx2d.measureText(text).width;
		measureCache[key] = w;
		return w;
	}

	function stripRich(text) {
		return text
			.replace(/<br\s*\/?>/gi, "\n")
			.replace(/<[^>]+>/g, "")
			.replace(/&lt;/g, "<")
			.replace(/&gt;/g, ">")
			.replace(/&amp;/g, "&")
			.replace(/&quot;/g, '"')
			.replace(/&apos;/g, "'");
	}

	// Chia dòng như Roblox: xuống dòng tại khoảng trắng; từ dài hơn khung thì để tràn
	function wrapLines(text, f, size, maxWidth, wrap) {
		var out = [];
		var paragraphs = text.split("\n");
		for (var i = 0; i < paragraphs.length; i++) {
			var para = paragraphs[i];
			if (!wrap) {
				out.push(para);
				continue;
			}
			var words = para.split(/( +)/);
			var line = "";
			for (var j = 0; j < words.length; j++) {
				var word = words[j];
				if (word === "") continue;
				var candidate = line + word;
				if (line !== "" && /\S/.test(word) && textWidth(candidate.replace(/ +$/, ""), f, size) > maxWidth + 0.5) {
					out.push(line.replace(/ +$/, ""));
					line = word;
				} else {
					line = candidate;
				}
			}
			out.push(line.replace(/ +$/, ""));
		}
		return out;
	}

	function linesWidth(lines, f, size) {
		var w = 0;
		for (var i = 0; i < lines.length; i++) w = Math.max(w, textWidth(lines[i], f, size));
		return w;
	}

	// ===== Tiện ích dữ liệu =====
	function kids(node) {
		return Array.isArray(node.k) ? node.k : [];
	}
	function comp(node, cls) {
		var list = kids(node);
		for (var i = 0; i < list.length; i++) if (list[i].c === cls) return list[i];
		return null;
	}
	function comps(node, cls) {
		return kids(node).filter(function (k) {
			return k.c === cls;
		});
	}
	function guiChildren(node) {
		return kids(node).filter(function (k) {
			return GUI_CLASSES[k.c] && k.p.Visible !== false;
		});
	}
	function udim2(v) {
		return v || [0, 0, 0, 0];
	}
	function rgba(c, alpha) {
		if (!c) c = [255, 255, 255];
		return "rgba(" + c[0] + "," + c[1] + "," + c[2] + "," + Math.max(0, Math.min(1, alpha)).toFixed(3) + ")";
	}

	// ===== Dàn trang =====
	function padOf(node, w, h) {
		var pad = comp(node, "UIPadding");
		if (!pad) return { l: 0, r: 0, t: 0, b: 0 };
		var P = pad.p;
		function u(v, base) {
			return v ? v[0] * base + v[1] : 0;
		}
		return { l: u(P.PaddingLeft, w), r: u(P.PaddingRight, w), t: u(P.PaddingTop, h), b: u(P.PaddingBottom, h) };
	}

	function ownScale(node) {
		var s = 1;
		comps(node, "UIScale").forEach(function (c) {
			s *= c.p.Scale === undefined ? 1 : c.p.Scale;
		});
		return s;
	}

	function applyConstraints(node, w, h) {
		var sc = comp(node, "UISizeConstraint");
		if (sc) {
			var min = sc.p.MinSize || [0, 0];
			var max = sc.p.MaxSize || [1e9, 1e9];
			w = Math.min(Math.max(w, min[0]), max[0] >= 1e30 ? 1e9 : max[0]);
			h = Math.min(Math.max(h, min[1]), max[1] >= 1e30 ? 1e9 : max[1]);
		}
		var ar = comp(node, "UIAspectRatioConstraint");
		if (ar) {
			var ratio = ar.p.AspectRatio || 1;
			var type = ar.p.AspectType || "FitWithinMaxSize";
			var dom = ar.p.DominantAxis || "Width";
			if (type === "ScaleWithParentSize") {
				if (dom === "Width") h = w / ratio;
				else w = h * ratio;
			} else {
				// FitWithinMaxSize: thu nhỏ trong khung
				if (w / h > ratio) w = h * ratio;
				else h = w / ratio;
			}
		}
		return [Math.max(0, w), Math.max(0, h)];
	}

	function textInfo(node, w, h, wrapWidth) {
		var p = node.p;
		var raw = p.Text || "";
		if (node.c === "TextBox" && raw === "" && p.PlaceholderText) raw = p.PlaceholderText;
		var text = p.RichText ? stripRich(raw) : raw;
		var f = fontOf(p);
		var lineH = p.LineHeight || 1;
		var tsc = comp(node, "UITextSizeConstraint");
		var size = p.TextSize || 14;
		var wrap = !!p.TextWrapped;
		var lines;
		if (p.TextScaled) {
			var lo = Math.max(1, tsc && tsc.p.MinTextSize ? tsc.p.MinTextSize : 1);
			var hi = Math.min(100, tsc && tsc.p.MaxTextSize ? tsc.p.MaxTextSize : 100);
			var best = lo;
			for (var s = Math.floor(hi); s >= lo; s--) {
				var ls = wrapLines(text, f, s, w, true);
				if (linesWidth(ls, f, s) <= w + 0.5 && ls.length * s * lineH <= h + 0.5) {
					best = s;
					break;
				}
			}
			size = best;
			wrap = true;
			lines = wrapLines(text, f, size, w, true);
		} else {
			if (tsc && tsc.p.MaxTextSize) size = Math.min(size, tsc.p.MaxTextSize);
			lines = wrapLines(text, f, size, wrapWidth !== undefined ? wrapWidth : w, wrap);
		}
		var bw = text === "" ? 0 : linesWidth(lines, f, size);
		var bh = text === "" ? 0 : lines.length * size * lineH;
		return { text: text, raw: raw, f: f, size: size, lines: lines, bw: bw, bh: bh, wrap: wrap, lineH: lineH };
	}

	// Kích thước trước khi tự giãn
	function baseSize(node, pw, ph) {
		var p = node.p;
		var s = udim2(p.Size);
		var w, h;
		var sc = p.SizeConstraint || "RelativeXY";
		if (sc === "RelativeXX") {
			w = pw * s[0] + s[1];
			h = pw * s[2] + s[3];
		} else if (sc === "RelativeYY") {
			w = ph * s[0] + s[1];
			h = ph * s[2] + s[3];
		} else {
			w = pw * s[0] + s[1];
			h = ph * s[2] + s[3];
		}
		return [w, h];
	}

	// measure: tính node._w, node._h, vị trí con (con._x, con._y tính trong hộp nội dung của node)
	// forced = [w, h] khi ô lưới ép kích thước
	function measure(node, pw, ph, forced) {
		var p = node.p;
		var size = forced ? forced.slice() : baseSize(node, pw, ph);
		var w = size[0];
		var h = size[1];
		var auto = p.AutomaticSize || "None";
		var autoX = auto === "X" || auto === "XY";
		var autoY = auto === "Y" || auto === "XY";
		var c = applyConstraints(node, w, h);
		w = c[0];
		h = c[1];
		var pad = padOf(node, w, h);
		var isScroll = node.c === "ScrollingFrame";
		var cs = isScroll ? udim2(p.CanvasSize) : null;

		function contentBox(W, H) {
			if (isScroll) {
				// Khung cuộn: canvas không nhỏ hơn khung; thanh cuộn chiếm chỗ nếu có ScrollBarInset
				var inset = p.VerticalScrollBarInset === "ScrollBar" || p.VerticalScrollBarInset === "Always" ? p.ScrollBarThickness || 12 : 0;
				return [
					Math.max(W - inset, W * cs[0] + cs[1]) - pad.l - pad.r,
					Math.max(H, H * cs[2] + cs[3]) - pad.t - pad.b,
				];
			}
			return [W - pad.l - pad.r, H - pad.t - pad.b];
		}

		var box = contentBox(w, h);
		var ext = layoutChildren(node, box[0], box[1], autoX, autoY);
		var tinfo = null;
		if (TEXT_CLASSES[node.c]) {
			tinfo = textInfo(node, box[0], box[1], autoX ? 1e9 : box[0]);
		}
		if (autoX || autoY) {
			var needW = ext.w;
			var needH = ext.h;
			if (tinfo) {
				needW = Math.max(needW, tinfo.bw);
				needH = Math.max(needH, tinfo.bh);
			}
			var nw = autoX ? Math.max(w, needW + pad.l + pad.r) : w;
			var nh = autoY ? Math.max(h, needH + pad.t + pad.b) : h;
			if (nw !== w || nh !== h) {
				w = nw;
				h = nh;
				pad = padOf(node, w, h);
				box = contentBox(w, h);
				ext = layoutChildren(node, box[0], box[1], false, false);
				if (tinfo) tinfo = textInfo(node, box[0], box[1]);
			}
		}
		if (isScroll) {
			var canvasW = Math.max(w, w * cs[0] + cs[1]);
			var canvasH = Math.max(h, h * cs[2] + cs[3]);
			var acs = p.AutomaticCanvasSize || "None";
			if (acs === "Y" || acs === "XY") canvasH = Math.max(canvasH, ext.h + pad.t + pad.b);
			if (acs === "X" || acs === "XY") canvasW = Math.max(canvasW, ext.w + pad.l + pad.r);
			node._canvas = [canvasW, canvasH];
		}
		node._w = w;
		node._h = h;
		node._pad = pad;
		node._text = tinfo;
		node._scale = ownScale(node);
		return node;
	}

	function sortChildren(list, layout) {
		var order = layout && layout.p.SortOrder === "Name" ? "Name" : "LayoutOrder";
		var withIndex = list.map(function (n, i) {
			return { n: n, i: i };
		});
		withIndex.sort(function (a, b) {
			if (order === "Name") {
				if (a.n.n < b.n.n) return -1;
				if (a.n.n > b.n.n) return 1;
				return a.i - b.i;
			}
			var la = a.n.p.LayoutOrder || 0;
			var lb = b.n.p.LayoutOrder || 0;
			return la !== lb ? la - lb : a.i - b.i;
		});
		return withIndex.map(function (x) {
			return x.n;
		});
	}

	function layoutChildren(node, cw, ch, autoX, autoY) {
		var children = guiChildren(node);
		var list = comp(node, "UIListLayout");
		var grid = comp(node, "UIGridLayout");
		var ext = { w: 0, h: 0 };
		if (list) {
			var L = list.p;
			var horizontal = L.FillDirection === "Horizontal";
			var padU = L.Padding || [0, 0];
			var gap = padU[0] * (horizontal ? cw : ch) + padU[1];
			var sorted = sortChildren(children, list);
			sorted.forEach(function (child) {
				measure(child, cw, ch);
			});
			var lines = [[]];
			var mainLimit = horizontal ? cw : ch;
			var cursor = 0;
			sorted.forEach(function (child) {
				var s = child._scale;
				var main = (horizontal ? child._w : child._h) * s;
				var line = lines[lines.length - 1];
				if (L.Wraps && line.length > 0 && cursor + main > mainLimit + 0.5) {
					lines.push([]);
					cursor = 0;
					line = lines[lines.length - 1];
				}
				line.push(child);
				cursor += main + gap;
			});
			var crossCursor = 0;
			var totalMain = 0;
			var lineInfos = lines.map(function (line) {
				var mainSize = 0;
				var cross = 0;
				line.forEach(function (child, i) {
					var s = child._scale;
					mainSize += (horizontal ? child._w : child._h) * s + (i > 0 ? gap : 0);
					cross = Math.max(cross, (horizontal ? child._h : child._w) * s);
				});
				totalMain = Math.max(totalMain, mainSize);
				return { main: mainSize, cross: cross };
			});
			var totalCross = 0;
			lineInfos.forEach(function (li) {
				totalCross += li.cross;
			});
			var hAlign = L.HorizontalAlignment || "Left";
			var vAlign = L.VerticalAlignment || "Top";
			lines.forEach(function (line, li) {
				var info = lineInfos[li];
				var mainStart;
				var mainAlign = horizontal ? hAlign : vAlign;
				var avail = horizontal ? cw : ch;
				if (mainAlign === "Center") mainStart = (avail - info.main) / 2;
				else if (mainAlign === "Right" || mainAlign === "Bottom") mainStart = avail - info.main;
				else mainStart = 0;
				if ((horizontal && autoX) || (!horizontal && autoY)) mainStart = 0;
				var pos = mainStart;
				line.forEach(function (child) {
					var s = child._scale;
					var cw2 = child._w * s;
					var ch2 = child._h * s;
					var crossAlign = horizontal ? vAlign : hAlign;
					var crossAvail = lines.length > 1 ? info.cross : horizontal ? ch : cw;
					var crossSize = horizontal ? ch2 : cw2;
					var crossPos;
					if (crossAlign === "Center") crossPos = (crossAvail - crossSize) / 2;
					else if (crossAlign === "Right" || crossAlign === "Bottom") crossPos = crossAvail - crossSize;
					else crossPos = 0;
					if (lines.length === 1 && ((horizontal && autoY) || (!horizontal && autoX))) crossPos = 0;
					crossPos += crossCursor;
					if (horizontal) {
						child._x = pos;
						child._y = crossPos;
					} else {
						child._x = crossPos;
						child._y = pos;
					}
					child._inLayout = true;
					pos += (horizontal ? cw2 : ch2) + gap;
				});
				crossCursor += info.cross + (L.Wraps ? gap : 0);
			});
			if (horizontal) {
				ext.w = totalMain;
				ext.h = totalCross;
			} else {
				ext.w = totalCross;
				ext.h = totalMain;
			}
			return ext;
		}
		if (grid) {
			var G = grid.p;
			var cell = udim2(G.CellSize || [0, 100, 0, 100]);
			var cpad = udim2(G.CellPadding || [0, 5, 0, 5]);
			var cellW = cw * cell[0] + cell[1];
			var cellH = ch * cell[2] + cell[3];
			var gapX = cw * cpad[0] + cpad[1];
			var gapY = ch * cpad[2] + cpad[3];
			var horizontalFill = (G.FillDirection || "Horizontal") === "Horizontal";
			var sortedG = sortChildren(children, grid);
			var perLine;
			if (horizontalFill) perLine = Math.max(1, Math.floor((cw + gapX + 0.5) / (cellW + gapX)));
			else perLine = Math.max(1, Math.floor((ch + gapY + 0.5) / (cellH + gapY)));
			if (G.FillDirectionMaxCells > 0) perLine = Math.min(perLine, G.FillDirectionMaxCells);
			var count = sortedG.length;
			var linesN = Math.ceil(count / perLine);
			var cols = horizontalFill ? Math.min(perLine, count) : linesN;
			var rows = horizontalFill ? linesN : Math.min(perLine, count);
			var blockW = cols * cellW + Math.max(0, cols - 1) * gapX;
			var blockH = rows * cellH + Math.max(0, rows - 1) * gapY;
			var ox = 0;
			var oy = 0;
			var hA = G.HorizontalAlignment || "Left";
			var vA = G.VerticalAlignment || "Top";
			if (hA === "Center") ox = (cw - blockW) / 2;
			else if (hA === "Right") ox = cw - blockW;
			if (vA === "Center") oy = (ch - blockH) / 2;
			else if (vA === "Bottom") oy = ch - blockH;
			if (autoX) ox = 0;
			if (autoY) oy = 0;
			sortedG.forEach(function (child, i) {
				var col = horizontalFill ? i % perLine : Math.floor(i / perLine);
				var row = horizontalFill ? Math.floor(i / perLine) : i % perLine;
				measure(child, cw, ch, [cellW, cellH]);
				child._x = ox + col * (cellW + gapX);
				child._y = oy + row * (cellH + gapY);
				child._inLayout = true;
			});
			ext.w = blockW;
			ext.h = blockH;
			return ext;
		}
		children.forEach(function (child) {
			measure(child, cw, ch);
			var p = child.p;
			var pos = udim2(p.Position);
			var anchor = p.AnchorPoint || [0, 0];
			child._x = cw * pos[0] + pos[1] - anchor[0] * child._w;
			child._y = ch * pos[2] + pos[3] - anchor[1] * child._h;
			var size = udim2(p.Size);
			// Con dùng tỉ lệ theo trục đang tự giãn thì không tính vào kích thước cần
			if (!(autoX && (size[0] !== 0 || pos[0] !== 0))) ext.w = Math.max(ext.w, child._x + child._w);
			if (!(autoY && (size[2] !== 0 || pos[2] !== 0))) ext.h = Math.max(ext.h, child._y + child._h);
		});
		return ext;
	}

	// ===== Vẽ =====
	function gradientCss(grad, baseColor, baseAlpha) {
		var G = grad.p;
		var colors = G.Color || [
			[0, 255, 255, 255],
			[1, 255, 255, 255],
		];
		var trans = G.Transparency || [
			[0, 0],
			[1, 0],
		];
		var times = {};
		colors.forEach(function (k) {
			times[k[0]] = 1;
		});
		trans.forEach(function (k) {
			times[k[0]] = 1;
		});
		var ts = Object.keys(times)
			.map(Number)
			.sort(function (a, b) {
				return a - b;
			});
		function sampleColor(t) {
			for (var i = 0; i < colors.length - 1; i++) {
				var a = colors[i];
				var b = colors[i + 1];
				if (t >= a[0] && t <= b[0]) {
					var u = b[0] === a[0] ? 0 : (t - a[0]) / (b[0] - a[0]);
					return [a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u, a[3] + (b[3] - a[3]) * u];
				}
			}
			var last = colors[colors.length - 1];
			return [last[1], last[2], last[3]];
		}
		function sampleT(t) {
			for (var i = 0; i < trans.length - 1; i++) {
				var a = trans[i];
				var b = trans[i + 1];
				if (t >= a[0] && t <= b[0]) {
					var u = b[0] === a[0] ? 0 : (t - a[0]) / (b[0] - a[0]);
					return a[1] + (b[1] - a[1]) * u;
				}
			}
			return trans[trans.length - 1][1];
		}
		var offset = G.Offset || [0, 0];
		var rot = G.Rotation || 0;
		var along = Math.cos((rot * Math.PI) / 180) * offset[0] + Math.sin((rot * Math.PI) / 180) * offset[1];
		var stops = ts.map(function (t) {
			var c = sampleColor(t);
			var a = (1 - sampleT(t)) * baseAlpha;
			var col = [
				Math.round((c[0] * baseColor[0]) / 255),
				Math.round((c[1] * baseColor[1]) / 255),
				Math.round((c[2] * baseColor[2]) / 255),
			];
			return rgba(col, a) + " " + ((t + along) * 100).toFixed(1) + "%";
		});
		return "linear-gradient(" + (rot + 90) + "deg, " + stops.join(", ") + ")";
	}

	function gradientMid(grad) {
		var colors = grad.p.Color || [[0, 255, 255, 255]];
		var r = 0, g = 0, b = 0;
		colors.forEach(function (k) {
			r += k[1];
			g += k[2];
			b += k[3];
		});
		return [r / colors.length, g / colors.length, b / colors.length];
	}

	function cornerRadius(node) {
		var corner = comp(node, "UICorner");
		if (!corner) return 0;
		var r = corner.p.CornerRadius || [0, 8];
		var m = Math.min(node._w, node._h);
		return Math.min(m / 2, r[0] * m + r[1]);
	}

	function richToHtml(text) {
		var esc = text.replace(/&(?!(lt|gt|amp|quot|apos);)/g, "&amp;");
		return esc
			.replace(/<br\s*\/?>/gi, "<br>")
			.replace(/<font([^>]*)>/gi, function (_, attrs) {
				var style = "";
				var color = /color\s*=\s*["']?(#[0-9a-fA-F]{6}|rgb\([^)]*\))/i.exec(attrs);
				if (color) style += "color:" + color[1] + ";";
				var size = /size\s*=\s*["']?(\d+)/i.exec(attrs);
				if (size) style += "font-size:" + size[1] + "px;";
				var weight = /weight\s*=\s*["']?(\w+)/i.exec(attrs);
				if (weight) style += "font-weight:" + ({ bold: 700, heavy: 900, medium: 500 }[weight[1].toLowerCase()] || weight[1]) + ";";
				return '<span style="' + style + '">';
			})
			.replace(/<\/font>/gi, "</span>")
			.replace(/<stroke[^>]*>/gi, "<span>")
			.replace(/<\/stroke>/gi, "</span>")
			.replace(/<(\/?)(b|i|u|s)>/gi, "<$1$2>")
			.replace(/<\/?(uppercase|smallcaps|sc|uc|mark[^>]*)>/gi, "");
	}

	var ISSUES = [];
	function issue(kind, node, detail) {
		ISSUES.push({ kind: kind, path: node._path, detail: detail, el: node._el });
	}

	function render(node, parentEl, ctx) {
		var p = node.p;
		var el = document.createElement("div");
		el.className = "rb " + node.c;
		node._el = el;
		var left = ctx.offsetX + node._x;
		var top = ctx.offsetY + node._y;
		el.style.left = left + "px";
		el.style.top = top + "px";
		el.style.width = node._w + "px";
		el.style.height = node._h + "px";
		el.style.zIndex = String(p.ZIndex === undefined ? 1 : p.ZIndex);
		el.dataset.path = node._path;
		var transforms = [];
		var scale = node._scale;
		if (scale !== 1) {
			if (node._inLayout) {
				el.style.transformOrigin = "0 0";
			} else {
				var a = p.AnchorPoint || [0, 0];
				el.style.transformOrigin = a[0] * 100 + "% " + a[1] * 100 + "%";
			}
			transforms.push("scale(" + scale + ")");
		}
		if (p.Rotation) transforms.push("rotate(" + p.Rotation + "deg)");
		if (transforms.length) el.style.transform = transforms.join(" ");

		var radius = cornerRadius(node);
		if (radius > 0) el.style.borderRadius = radius + "px";

		var bgT = p.BackgroundTransparency === undefined ? 0 : p.BackgroundTransparency;
		var bg = p.BackgroundColor3 || [163, 162, 165];
		var gradient = comps(node, "UIGradient").filter(function (g) {
			return g.p.Enabled !== false;
		})[0];
		var groupGradient = node.c === "CanvasGroup" && gradient;
		if (bgT < 1) {
			if (gradient && !groupGradient) el.style.background = gradientCss(gradient, bg, 1 - bgT);
			else el.style.background = rgba(bg, 1 - bgT);
			if (p.BorderSizePixel > 0 && radius === 0) {
				el.style.outline = p.BorderSizePixel + "px solid " + rgba(p.BorderColor3 || [27, 42, 53], 1 - bgT);
			}
		}
		var shadows = [];
		var isText = !!TEXT_CLASSES[node.c];
		var textStroke = null;
		comps(node, "UIStroke").forEach(function (s) {
			var S = s.p;
			if (S.Enabled === false) return;
			var alpha = 1 - (S.Transparency || 0);
			if (alpha <= 0) return;
			var mode = S.ApplyStrokeMode || "Contextual";
			if (isText && mode === "Contextual") {
				textStroke = { color: S.Color || [0, 0, 0], thickness: S.Thickness || 1, alpha: alpha };
			} else {
				shadows.push("0 0 0 " + (S.Thickness || 1) + "px " + rgba(S.Color || [0, 0, 0], alpha));
			}
		});
		if (shadows.length) el.style.boxShadow = shadows.join(", ");

		var clips = p.ClipsDescendants || node.c === "ScrollingFrame" || node.c === "CanvasGroup";
		var groupAlpha = node.c === "CanvasGroup" ? 1 - (p.GroupTransparency || 0) : 1;
		if (groupAlpha < 1) el.style.opacity = String(groupAlpha);
		if (groupAlpha <= 0.001) el.style.visibility = "hidden";

		parentEl.appendChild(el);

		// Lớp nội dung (con) — cắt theo khung nếu ClipsDescendants / ScrollingFrame / CanvasGroup
		var inner = el;
		if (clips) {
			inner = document.createElement("div");
			inner.className = "clip";
			if (node.c === "CanvasGroup" && radius > 0) inner.style.borderRadius = radius + "px";
			el.appendChild(inner);
		}

		if (node.c === "ImageLabel" || node.c === "ImageButton") renderImage(node, el);
		if (node.c === "ViewportFrame") {
			var vp = document.createElement("div");
			vp.className = "viewport3d";
			vp.textContent = "3D";
			el.appendChild(vp);
		}
		if (isText) renderText(node, el, textStroke, gradient && !groupGradient ? gradient : null, ctx);

		var childCtx = {
			offsetX: node._pad.l,
			offsetY: node._pad.t,
			scale: ctx.scale * scale,
			clipRect: ctx.clipRect,
		};
		guiChildren(node).forEach(function (child, i) {
			child._path = node._path + "/" + child.n;
			render(child, inner, childCtx);
		});

		if (groupGradient) {
			var overlay = document.createElement("div");
			overlay.className = "group-tint";
			overlay.style.background = gradientCss(groupGradient, [255, 255, 255], 1);
			overlay.style.zIndex = "100000";
			if (radius > 0) overlay.style.borderRadius = radius + "px";
			inner.appendChild(overlay);
		}

		if (node.c === "ScrollingFrame" && node._canvas) {
			var canvasH = node._canvas[1];
			var thick = p.ScrollBarThickness === undefined ? 12 : p.ScrollBarThickness;
			if (canvasH > node._h + 1 && thick > 0 && (p.ScrollingDirection || "XY") !== "X") {
				var bar = document.createElement("div");
				bar.className = "scrollbar";
				var frac = node._h / canvasH;
				bar.style.width = thick + "px";
				bar.style.height = Math.max(20, node._h * frac) + "px";
				bar.style.background = rgba(p.ScrollBarImageColor3 || [255, 255, 255], 1 - (p.ScrollBarImageTransparency || 0));
				el.appendChild(bar);
			}
		}

		// Nút quá nhỏ trên điện thoại (đo sau khi vẽ: tính cả UIScale)
		if (BUTTON_CLASSES[node.c]) node._checkTouch = true;
		if (node.disabled) el.classList.add("disabled-attr");
	}

	function renderImage(node, el) {
		var p = node.p;
		var img = p.Image || "";
		if (img === "") return;
		var div = document.createElement("div");
		div.className = "img";
		var alpha = 1 - (p.ImageTransparency || 0);
		div.style.opacity = String(alpha);
		var r = cornerRadius(node);
		if (r > 0) {
			div.style.borderRadius = r + "px";
			div.style.overflow = "hidden";
		}
		if (/rbxthumb|AvatarHeadShot/i.test(img)) {
			div.classList.add("avatar");
		} else {
			div.classList.add("placeholder");
			div.textContent = "IMG";
		}
		el.appendChild(div);
	}

	function renderText(node, el, stroke, gradient, ctx) {
		var p = node.p;
		var t = node._text;
		if (!t || t.text === "") return;
		var div = document.createElement("div");
		div.className = "txt";
		var xa = p.TextXAlignment || "Center";
		var ya = p.TextYAlignment || "Center";
		div.style.font = cssFont(t.f, t.size);
		div.style.lineHeight = t.size * t.lineH + "px";
		div.style.textAlign = { Left: "left", Right: "right", Center: "center" }[xa] || "center";
		div.style.justifyContent = { Left: "flex-start", Right: "flex-end", Center: "center" }[xa] || "center";
		div.style.alignItems = { Top: "flex-start", Bottom: "flex-end", Center: "center" }[ya] || "center";
		div.style.left = node._pad.l + "px";
		div.style.top = node._pad.t + "px";
		div.style.width = Math.max(0, node._w - node._pad.l - node._pad.r) + "px";
		div.style.height = Math.max(0, node._h - node._pad.t - node._pad.b) + "px";
		var color = p.TextColor3 || [0, 0, 0];
		var alpha = 1 - (p.TextTransparency || 0);
		var span = document.createElement("span");
		var boxW = node._w - node._pad.l - node._pad.r;
		var truncated = false;
		var lines = t.lines;
		if (p.TextTruncate === "AtEnd" && !p.TextScaled) {
			lines = lines.map(function (line) {
				if (textWidth(line, t.f, t.size) <= boxW + 0.5) return line;
				truncated = true;
				var s = line;
				while (s.length > 0 && textWidth(s + "…", t.f, t.size) > boxW) s = s.slice(0, -1);
				return s + "…";
			});
		}
		if (p.RichText) {
			span.innerHTML = richToHtml(t.raw);
			span.style.whiteSpace = t.wrap ? "pre-wrap" : "pre";
			if (t.wrap) span.style.maxWidth = boxW + "px";
		} else {
			span.textContent = lines.join("\n");
			span.style.whiteSpace = "pre";
		}
		// UIGradient trên chữ: nhân màu chữ với màu giữa của gradient (đủ gần, và giữ được viền chữ)
		if (gradient) {
			var mid = gradientMid(gradient);
			color = [
				Math.round((color[0] * mid[0]) / 255),
				Math.round((color[1] * mid[1]) / 255),
				Math.round((color[2] * mid[2]) / 255),
			];
		}
		span.style.color = rgba(color, alpha);
		var shadows = [];
		if (stroke) {
			var sw = stroke.thickness;
			var sc = rgba(stroke.color, stroke.alpha * alpha);
			// viền chữ: vẽ bằng nhiều bóng quanh chữ (giống UIStroke Contextual)
			var steps = 16;
			for (var i = 0; i < steps; i++) {
				var ang = (i / steps) * Math.PI * 2;
				shadows.push((Math.cos(ang) * sw).toFixed(2) + "px " + (Math.sin(ang) * sw).toFixed(2) + "px 0 " + sc);
			}
		}
		if (p.TextStrokeTransparency !== undefined && p.TextStrokeTransparency < 1) {
			var lc = rgba(p.TextStrokeColor3 || [0, 0, 0], (1 - p.TextStrokeTransparency) * alpha);
			shadows.push("1px 0 0 " + lc, "-1px 0 0 " + lc, "0 1px 0 " + lc, "0 -1px 0 " + lc);
		}
		if (shadows.length) span.style.textShadow = shadows.join(", ");
		div.appendChild(span);
		el.appendChild(div);

		// Dò lỗi chữ
		var auto = p.AutomaticSize || "None";
		var boxH = node._h - node._pad.t - node._pad.b;
		var effective = t.size * ctx.scale * node._scale;
		node._effectiveText = effective;
		if (!p.TextScaled && !truncated) {
			var overW = t.bw - boxW;
			var overH = t.bh - boxH;
			if (overW > 2 && auto !== "X" && auto !== "XY") {
				issue("text-overflow", node, "chữ rộng " + Math.round(t.bw) + "px > khung " + Math.round(boxW) + "px: \"" + t.text.slice(0, 60) + "\"");
				el.classList.add("dbg-overflow");
			} else if (overH > 3 && auto !== "Y" && auto !== "XY" && t.lines.length > 1) {
				issue("text-overflow", node, "chữ cao " + Math.round(t.bh) + "px > khung " + Math.round(boxH) + "px (" + t.lines.length + " dòng): \"" + t.text.slice(0, 60) + "\"");
				el.classList.add("dbg-overflow");
			}
		}
		if (p.TextScaled) {
			var fitW = linesWidth(t.lines, t.f, t.size) <= boxW + 0.5;
			var fitH = t.lines.length * t.size * t.lineH <= boxH + 0.5;
			if (!fitW || !fitH) {
				issue("text-overflow", node, "TextScaled không vừa (từ quá dài): \"" + t.text.slice(0, 60) + "\"");
				el.classList.add("dbg-overflow");
			}
		}
		if (/[\uD83C-\uDBFF☀-➿]/.test(t.text)) node._hasEmoji = true;
		node._textAlpha = alpha;
		node._textColor = color;
		node._hasStroke = !!stroke || (p.TextStrokeTransparency !== undefined && p.TextStrokeTransparency < 0.7);
	}

	function luminance(c) {
		var a = c.map(function (v) {
			v /= 255;
			return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
		});
		return 0.2126 * a[0] + 0.7152 * a[1] + 0.0722 * a[2];
	}
	function contrast(a, b) {
		var la = luminance(a);
		var lb = luminance(b);
		return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
	}

	// Màu nền thật phía sau một nút chữ: tổ tiên gần nhất có nền đặc
	function backgroundBehind(chain) {
		for (var i = chain.length - 1; i >= 0; i--) {
			var n = chain[i];
			var t = n.p.BackgroundTransparency === undefined ? 0 : n.p.BackgroundTransparency;
			if (GUI_CLASSES[n.c] && t < 0.35) return n.p.BackgroundColor3 || [163, 162, 165];
		}
		return null;
	}

	function postChecks(node, chain, meta) {
		var nextChain = chain.concat([node]);
		var decorative = /IconShapes/.test(node._path || "");
		if (!decorative && node._text && node._text.text !== "" && node._textAlpha > 0.5) {
			var minPx = meta.touch ? 11 : 12;
			if (node._effectiveText < minPx - 0.01 && node._text.text.replace(/\s/g, "").length > 1) {
				issue("text-tiny", node, "chữ " + node._effectiveText.toFixed(1) + "px trên màn hình: \"" + node._text.text.slice(0, 40) + "\"");
			}
			var bg = backgroundBehind(nextChain);
			var selfBg = node.p.BackgroundTransparency !== undefined && node.p.BackgroundTransparency < 0.35;
			if (bg && !node._hasStroke) {
				var ratio = contrast(node._textColor, selfBg ? node.p.BackgroundColor3 : bg);
				if (ratio < 3) issue("contrast", node, "tương phản " + ratio.toFixed(2) + ":1 \"" + node._text.text.slice(0, 40) + "\"");
			}
		}
		if (node._checkTouch && meta.touch && node._el) {
			var r = node._el.getBoundingClientRect();
			if (r.width > 0 && r.height > 0 && (r.width < 36 || r.height < 36)) {
				issue("touch-small", node, "nút " + Math.round(r.width) + "×" + Math.round(r.height) + "px");
			}
		}
		guiChildren(node).forEach(function (child) {
			postChecks(child, nextChain, meta);
		});
	}

	function offscreenChecks(node, meta, area, reported) {
		if (!node._el) return;
		var p = node.p;
		var opaque = (p.BackgroundTransparency === undefined ? 0 : p.BackgroundTransparency) < 0.9 || (node._text && node._text.text);
		var r = node._el.getBoundingClientRect();
		if (!reported && opaque && node.n !== "WindowBackdrop" && r.width > 8 && r.height > 8 && node._el.style.visibility !== "hidden") {
			var tol = 2;
			if (r.left < area.left - tol || r.top < area.top - tol || r.right > area.right + tol || r.bottom > area.bottom + tol) {
				issue("offscreen", node, "khung " + Math.round(r.left) + "," + Math.round(r.top) + " " + Math.round(r.width) + "×" + Math.round(r.height) + " vượt vùng giao diện");
				reported = true;
			}
		}
		if (p.ClipsDescendants || node.c === "ScrollingFrame" || node.c === "CanvasGroup") reported = true;
		guiChildren(node).forEach(function (child) {
			offscreenChecks(child, meta, area, reported);
		});
	}

	// ===== Cảnh nền + lớp phủ của Roblox =====
	function buildStage(meta) {
		var stage = document.getElementById("stage");
		stage.innerHTML = "";
		stage.style.width = meta.viewport[0] + "px";
		stage.style.height = meta.viewport[1] + "px";
		var bgEl = document.createElement("div");
		bgEl.className = "scene-bg";
		stage.appendChild(bgEl);
		var top = document.createElement("div");
		top.className = "topbar";
		top.style.height = meta.inset + "px";
		["menu", "chat"].forEach(function (k, i) {
			var b = document.createElement("div");
			b.className = "topbtn " + k;
			b.style.left = 12 + i * 52 + "px";
			top.appendChild(b);
		});
		stage.appendChild(top);
		return stage;
	}

	// Bảng người chơi (PlayerList) mặc định của Roblox: máy tính hiện ở góc trên phải khi có leaderstats
	function addPlayerList(stage, meta) {
		if (meta.touch || meta.playerList === false) return;
		var list = document.createElement("div");
		list.className = "playerlist";
		list.style.top = meta.inset + 4 + "px";
		list.innerHTML =
			'<div class="pl-head"><span>Người chơi</span><span>Lv</span><span>🪙</span></div>' +
			'<div class="pl-row"><span>NguoiChoi</span><span>24</span><span>128.4K</span></div>';
		stage.appendChild(list);
	}

	function addTouchControls(stage, meta) {
		if (!meta.touch) return;
		var small = Math.min(meta.viewport[0], meta.viewport[1]) <= 500;
		var jump = document.createElement("div");
		jump.className = "touch jump";
		var js = small ? 70 : 120;
		jump.style.width = js + "px";
		jump.style.height = js + "px";
		jump.style.left = meta.viewport[0] - (small ? 95 : 170) + "px";
		jump.style.top = meta.viewport[1] - (small ? 90 : 210) + "px";
		stage.appendChild(jump);
		var stick = document.createElement("div");
		stick.className = "touch stick";
		var ss = small ? 120 : 160;
		stick.style.width = ss + "px";
		stick.style.height = ss + "px";
		stick.style.left = (small ? 40 : 60) + "px";
		stick.style.top = meta.viewport[1] - ss - (small ? 30 : 60) + "px";
		stage.appendChild(stick);
	}

	window.renderSnapshot = function (data, options) {
		options = options || {};
		ISSUES = [];
		var stage = buildStage(data);
		var guis = (data.guis || []).slice().filter(function (g) {
			return g.p.Enabled !== false;
		});
		guis.sort(function (a, b) {
			return (a.p.DisplayOrder || 0) - (b.p.DisplayOrder || 0);
		});
		var W = data.viewport[0];
		var H = data.viewport[1];
		var results = [];
		guis.forEach(function (gui, gi) {
			var inset = gui.p.IgnoreGuiInset ? 0 : data.inset;
			var layer = document.createElement("div");
			layer.className = "screengui";
			layer.style.top = inset + "px";
			layer.style.width = W + "px";
			layer.style.height = H - inset + "px";
			layer.style.zIndex = String(10 + gi);
			stage.appendChild(layer);
			var root = { c: "Frame", n: gui.n, p: { Size: [1, 0, 1, 0], BackgroundTransparency: 1 }, k: gui.k };
			root._path = gui.n;
			measure(root, W, H - inset);
			guiChildren(root).forEach(function (child) {
				child._path = gui.n + "/" + child.n;
				render(child, layer, { offsetX: 0, offsetY: 0, scale: 1 });
			});
			results.push({ root: root, inset: inset });
		});
		addTouchControls(stage, data);
		addPlayerList(stage, data);
		var stageRect = stage.getBoundingClientRect();
		results.forEach(function (r) {
			guiChildren(r.root).forEach(function (child) {
				postChecks(child, [], data);
				offscreenChecks(child, data, {
					left: stageRect.left,
					top: stageRect.top + r.inset,
					right: stageRect.left + W,
					bottom: stageRect.top + H,
				}, false);
			});
		});
		document.body.classList.toggle("debug", !!options.debug);
		return ISSUES.map(function (i) {
			return { kind: i.kind, path: i.path, detail: i.detail };
		});
	};
})();
