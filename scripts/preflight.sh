#!/usr/bin/env bash
# Kiểm tra trước khi phát hành: lint, format, test, build và các ID trong Config.
# Lỗi chặn -> thoát mã 1. Cảnh báo (ID = 0, map mẫu...) chỉ in ra, trừ khi STRICT=1.
set -uo pipefail

cd "$(dirname "$0")/.."

FAIL=0
WARN=0
CONFIG="src/shared/Config.luau"

step() {
	echo "==> $1"
	shift
	if "$@"; then
		echo "    OK"
	else
		echo "    LỖI"
		FAIL=1
	fi
}
warn() {
	echo "  ! $*"
	WARN=1
}

step "selene src" selene src
step "stylua --check src" stylua --check src
step "lune run tests/run" lune run tests/run
step "rojo build" rojo build default.project.json -o "${OUTPUT:-game.rbxl}"

echo "==> Kiểm tra Config ($CONFIG)"
grep -qE 'VipGamePassId[[:space:]]*=[[:space:]]*0[,[:space:]]' "$CONFIG" && warn "Config.Premium.VipGamePassId = 0 (chưa có Game Pass VIP)"
grep -qE 'MonthlyPassProductId[[:space:]]*=[[:space:]]*0[,[:space:]]' "$CONFIG" && warn "Config.Premium.MonthlyPassProductId = 0 (chưa có Gói Tháng)"
n="$(grep -cE '\{[[:space:]]*ProductId[[:space:]]*=[[:space:]]*0[,[:space:]]' "$CONFIG")"
[[ "$n" != "0" ]] && warn "$n gói ngọc trai trong Config.DeveloperProducts còn ProductId = 0"
grep -qE 'BuildPlaceholderMap[[:space:]]*=[[:space:]]*true' "$CONFIG" &&
	warn "Config.World.BuildPlaceholderMap = true: server sẽ tự dựng map mẫu nếu Workspace chưa có Model 'Map'"
echo "  Config.DataStoreName = $(grep -oE 'DataStoreName[[:space:]]*=[[:space:]]*"[^"]*"' "$CONFIG" | sed 's/.*= *//')"
echo "  (Đổi tên DataStore = người chơi mất dữ liệu cũ. Chỉ đổi khi cố ý reset.)"

echo "==> Nhánh graphics"
git fetch -q origin graphics main 2>/dev/null || true
if git rev-parse -q --verify origin/graphics >/dev/null; then
	if git merge-base --is-ancestor origin/graphics origin/main 2>/dev/null; then
		echo "  graphics đã nằm trong main"
	else
		warn "nhánh graphics CHƯA merge vào main (cần chủ game quyết định)"
	fi
fi

echo
if [[ $FAIL == 1 ]]; then
	echo "KẾT QUẢ: CÓ LỖI, chưa phát hành được."
	exit 1
fi
if [[ $WARN == 1 ]]; then
	echo "KẾT QUẢ: sạch, nhưng còn cảnh báo ở trên."
	[[ "${STRICT:-0}" == "1" ]] && exit 1
	exit 0
fi
echo "KẾT QUẢ: sạch."
