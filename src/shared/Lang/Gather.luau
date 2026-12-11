-- Chuỗi song ngữ cho thu thập (nhà xí, ruộng lúa mì). Khóa đầy đủ: "Gather.<Khóa>" (xem shared/Locale.luau).

return {
	OuthouseGained = { vi = "+%d %s 💩", en = "+%d %s 💩" },
	OuthouseEmptyWait = {
		vi = "Nhà xí trống trơn mà bạn cũng chưa mắc... chờ thêm %d giây",
		en = "The outhouse is empty and you don't need to go yet... wait %d more seconds",
	},
	PoopStart = {
		vi = 'Nhà xí trống trơn... đành tự "sản xuất" vậy 🚽',
		en = "The outhouse is empty... guess you'll have to make your own 🚽",
	},
	PoopDone = {
		vi = "Xong việc, nhẹ cả người! +%d %s 💩",
		en = "Done, what a relief! +%d %s 💩",
	},
	PoopBusy = { vi = "Đang bận đi cầu, chờ chút!", en = "Busy on the toilet, hold on!" },
	PoopFallback = { vi = "🚽 Đang đi cầu... (%d giây)", en = "🚽 Doing your business... (%ds)" },
	PromptPoopAction = { vi = "Đi cầu", en = "Use the toilet" },

	WheatGained = { vi = "+%d %s 🌾", en = "+%d %s 🌾" },
	WheatWait = {
		vi = "Cây lúa này chưa mọc lại (còn %d giây)",
		en = "This wheat hasn't regrown yet (%ds left)",
	},
}
