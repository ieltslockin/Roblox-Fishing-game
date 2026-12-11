-- CharacterFX (HÌNH ẢNH — phần của phiên đồ họa): hoạt ảnh & hiệu ứng của nhân vật người chơi phía client.
-- Logic game (FishingController, CombatController, TrainingController) gọi các hàm dưới đây vào đúng thời điểm;
-- hiện tại đều để trống. Điền hoạt ảnh (AnimationId hoặc tween Motor6D), âm thanh, hạt... vào đây,
-- giữ nguyên tên và tham số hàm. Mọi hàm phải trả về ngay (dùng task.spawn nếu cần chờ).

local CharacterFX = {}

-- context: bảng chung của client (context.Gui, context.<TênController>)
function CharacterFX.init(_context) end

-- Câu cá
function CharacterFX.onThrowGroundBait(_waterPosition) end -- rải mồi nền (bọt nước nổi ở _waterPosition)
function CharacterFX.onAttachBait(_baitId) end -- gắn mồi lên cần
function CharacterFX.onCast(_bobberPosition, _inBubbles) end -- quăng câu
function CharacterFX.onReelCancel() end -- thu câu khi chưa có cá
function CharacterFX.onBite(_tier) end -- cá cắn câu (độ hiếm 1-10)
function CharacterFX.setReeling(_active) end -- bắt đầu / kết thúc mini-game kéo cá
function CharacterFX.setHolding(_holding) end -- đang giữ (kéo) / thả (cho dây chùng)
function CharacterFX.onReelResult(_reason, _fish) end -- "Caught" | "Snapped" | "Escaped" | "Exhausted" | "Junk" | "Fight" ...

-- Giao tranh
function CharacterFX.setFighting(_active) end
function CharacterFX.onDodge(_direction) end -- -1 trái, 1 phải
function CharacterFX.onHit(_damage, _unavoidable) end -- bị cá đánh trúng
function CharacterFX.onSkill(_skillId, _hasCutscene) end -- dùng kỹ năng (kỹ năng có cutscene thì CutsceneController lo phần chính)
function CharacterFX.onFightEnded(_result) end -- "Victory" | "Defeat" | "Fled" | "Escaped"

-- Tập luyện (phòng gym / võ đường / ngồi thiền) — _facilityId = "Gym" | "Dojo" | "Meditation" | nil (dừng)
function CharacterFX.setTraining(_facilityId) end

return CharacterFX
