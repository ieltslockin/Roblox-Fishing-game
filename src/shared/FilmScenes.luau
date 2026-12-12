-- FilmScenes: các cảnh quay devlog dựng sẵn (CHỈ chế độ dev: Studio hoặc Config.Dev.Admins).
--   Client (DevController): nút 🎬 hoặc phím ` / F2 -> chọn cảnh -> gửi DevCommand("Scene", id), ẩn nút dev cho
--   khung hình sạch, mở sẵn bảng cần quay (Open) và hiện thẻ nhắc việc cần làm.
--   Server (DevService): dựng cảnh theo Setup — cấp độ, đồ, dịch chuyển, dàn dựng con cá kế tiếp, gọi boss...
-- Tên / lời nhắc: Lang/Retention FilmScene<id>, FilmCue<id>.

local FilmScenes = {}

FilmScenes.List = {
	{ Id = 1, Setup = "GiantFish" },
	{ Id = 2, Setup = "BossCrowd" },
	{ Id = 3, Setup = "TamKick" },
	{ Id = 4, Setup = "Outhouse" },
	{ Id = 5, Setup = "Wheat" },
	{ Id = 6, Setup = "Craft", Open = "Craft" },
	{ Id = 7, Setup = "TapWater" },
	{ Id = 8, Setup = "TapWater" },
	{ Id = 9, Setup = "RareFight" },
	{ Id = 10, Setup = "Stats", Open = "Stats" },
	{ Id = 11, Setup = "Training", Open = "Training" },
	{ Id = 12, Setup = "BossDodge" },
	{ Id = 13, Setup = "TamMiss" },
	{ Id = 14, Setup = "TamKick" },
	{ Id = 15, Setup = "TamClimb" },
}

FilmScenes.ById = {}
for _, scene in FilmScenes.List do
	FilmScenes.ById[scene.Id] = scene
end

-- Nhóm theo mục trong kịch bản video
FilmScenes.Sections = {
	{ Key = "Retention.FilmSection1", Scenes = { 1, 2, 3 } },
	{ Key = "Retention.FilmSection4", Scenes = { 4, 5, 6, 7, 8, 9, 10, 11, 12 } },
	{ Key = "Retention.FilmSection5", Scenes = { 13, 14, 15 } },
}

-- Nơi tập cho cảnh 11
FilmScenes.TrainingFacility = "Gym"

return FilmScenes
