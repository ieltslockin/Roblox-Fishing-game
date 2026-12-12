-- FilmScenes: các cảnh quay devlog dựng sẵn (CHỈ chế độ dev: Studio hoặc Config.Dev.Admins).
--   Client (DevController): nút 🎬 hoặc phím F2 / ` -> chọn TỰ ĐỘNG (Controllers/AutoDirector chạy hết AutoOrder:
--   nhân vật tự lái, đặt góc máy, quay video từng cảnh bằng CaptureService rồi mời lưu vào thư viện Captures)
--   hoặc THỦ CÔNG (chọn từng cảnh: gửi DevCommand("Scene", id), ẩn nút dev, mở sẵn bảng cần quay, thẻ nhắc).
--   Server (DevService): dựng cảnh theo Setup — cấp độ, đồ, dịch chuyển, dàn dựng con cá kế tiếp, gọi boss...
-- Tên / lời nhắc: Lang/Retention FilmScene<id>, FilmCue<id>.

local FilmScenes = {}

-- Camera (chế độ tự động): góc máy đặt lúc vào cảnh, tính theo hướng nhân vật đang nhìn.
--   Yaw = độ quanh nhân vật (0 = trước mặt, 180 = sau lưng), Pitch = độ nhìn xuống, Distance = stud.
local FISHING_CAM = { Yaw = 150, Pitch = 18, Distance = 16 }
local BOSS_CAM = { Yaw = 165, Pitch = 22, Distance = 24 }
local FRONT_CAM = { Yaw = 40, Pitch = 15, Distance = 14 }
local UI_CAM = { Yaw = 35, Pitch = 10, Distance = 12 }

FilmScenes.List = {
	{ Id = 1, Setup = "GiantFish", Camera = FISHING_CAM },
	{ Id = 2, Setup = "BossCrowd", Camera = BOSS_CAM, MinPlayers = 2 },
	{ Id = 3, Setup = "TamKick", Camera = { Yaw = 90, Pitch = 12, Distance = 18 } },
	{ Id = 4, Setup = "Outhouse", Camera = FRONT_CAM },
	{ Id = 5, Setup = "Wheat", Camera = FRONT_CAM },
	{ Id = 6, Setup = "Craft", Open = "Craft", Camera = UI_CAM },
	{ Id = 7, Setup = "TapWater", Camera = FISHING_CAM },
	{ Id = 8, Setup = "TapWater", Camera = FISHING_CAM },
	{ Id = 9, Setup = "RareFight", Camera = FISHING_CAM },
	{ Id = 10, Setup = "Stats", Open = "Stats", Camera = UI_CAM },
	{ Id = 11, Setup = "Training", Open = "Training", Camera = UI_CAM },
	{ Id = 12, Setup = "BossDodge", Camera = BOSS_CAM },
	{ Id = 13, Setup = "TamMiss", Camera = FISHING_CAM },
	{ Id = 14, Setup = "TamKick", Camera = { Yaw = 90, Pitch = 12, Distance = 18 } },
	{ Id = 15, Setup = "TamClimb", Camera = { Yaw = 160, Pitch = 15, Distance = 20 } },
}

-- Chế độ tự động chạy lần lượt (gộp cảnh trùng: 3 = 14, 8 nằm trong 7; cảnh 2 cần >= 2 người chơi)
FilmScenes.AutoOrder = { 1, 7, 13, 14, 15, 4, 5, 6, 9, 10, 11, 12, 2 }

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

-- Nơi tập cho cảnh 11 (và 2 chỉ số tập ở đó)
FilmScenes.TrainingFacility = "Gym"
FilmScenes.TrainingStats = { "STR", "VIT" }
-- Công thức chế ở cảnh 6
FilmScenes.CraftRecipe = "GroundBait_1"

return FilmScenes
