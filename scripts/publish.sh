#!/usr/bin/env bash
# Build game bằng Rojo rồi xuất bản lên Roblox qua Open Cloud Place Publishing API.
#
# Biến môi trường:
#   ROBLOX_API_KEY  (bắt buộc, trừ khi SKIP_AUTH_HEADER=1) Open Cloud API key, quyền universe-places:write
#   UNIVERSE_ID     (bắt buộc) Universe ID của experience
#   PLACE_ID        (bắt buộc) Place ID của place cần ghi đè
#   VERSION_TYPE    Published (mặc định, người chơi thấy ngay) hoặc Saved (chỉ lưu, chưa công khai)
#   OUTPUT          file build, mặc định game.rbxl (.rbxl nhị phân, nhỏ hơn .rbxlx)
#   SKIP_BUILD=1    dùng file OUTPUT có sẵn, không build lại
#   SKIP_AUTH_HEADER=1  không gửi header x-api-key (khi proxy mạng tự chèn khóa, ví dụ phiên Claude cloud)
#   DRY_RUN=1       chỉ build và in lệnh, không tải lên
#
# Tài liệu: https://create.roblox.com/docs/cloud/guides/usage-place-publishing
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION_TYPE="${VERSION_TYPE:-Published}"
OUTPUT="${OUTPUT:-game.rbxl}"

die() {
	echo "Lỗi: $*" >&2
	exit 1
}

[[ -n "${UNIVERSE_ID:-}" ]] || die "chưa đặt UNIVERSE_ID"
[[ -n "${PLACE_ID:-}" ]] || die "chưa đặt PLACE_ID"
[[ "$UNIVERSE_ID" =~ ^[0-9]+$ ]] || die "UNIVERSE_ID phải là số"
[[ "$PLACE_ID" =~ ^[0-9]+$ ]] || die "PLACE_ID phải là số"
[[ "$VERSION_TYPE" == "Published" || "$VERSION_TYPE" == "Saved" ]] || die "VERSION_TYPE phải là Published hoặc Saved"
if [[ "${SKIP_AUTH_HEADER:-0}" != "1" && "${DRY_RUN:-0}" != "1" ]]; then
	[[ -n "${ROBLOX_API_KEY:-}" ]] || die "chưa đặt ROBLOX_API_KEY"
fi

case "$OUTPUT" in
*.rbxl) CONTENT_TYPE="application/octet-stream" ;;
*.rbxlx) CONTENT_TYPE="application/xml" ;;
*) die "OUTPUT phải là .rbxl hoặc .rbxlx" ;;
esac

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
	echo "==> rojo build -o $OUTPUT"
	rojo build default.project.json -o "$OUTPUT"
fi
[[ -s "$OUTPUT" ]] || die "không thấy file $OUTPUT"

URL="https://apis.roblox.com/universes/v1/${UNIVERSE_ID}/places/${PLACE_ID}/versions?versionType=${VERSION_TYPE}"
echo "==> POST $URL ($(wc -c <"$OUTPUT") byte, $CONTENT_TYPE)"

if [[ "${DRY_RUN:-0}" == "1" ]]; then
	echo "DRY_RUN=1: không tải lên."
	exit 0
fi

auth_args=()
if [[ "${SKIP_AUTH_HEADER:-0}" != "1" ]]; then
	# Truyền header qua stdin để khóa không hiện trong danh sách tiến trình (ps).
	auth_args=(-H @-)
fi

RESPONSE_FILE="$(mktemp)"
trap 'rm -f "$RESPONSE_FILE"' EXIT

HTTP_CODE="$(
	printf 'x-api-key: %s\n' "${ROBLOX_API_KEY:-}" | curl -sS --retry 3 --retry-delay 5 \
		-o "$RESPONSE_FILE" -w '%{http_code}' \
		-X POST "$URL" \
		"${auth_args[@]}" \
		-H "Content-Type: $CONTENT_TYPE" \
		--data-binary "@$OUTPUT"
)"

echo "HTTP $HTTP_CODE"
cat "$RESPONSE_FILE"
echo

if [[ "$HTTP_CODE" != "200" ]]; then
	case "$HTTP_CODE" in
	401) echo "Gợi ý: API key sai, hết hạn, hoặc IP máy này không nằm trong danh sách IP được phép của key." >&2 ;;
	403) echo "Gợi ý: key thiếu quyền universe-places:write cho đúng experience này." >&2 ;;
	404) echo "Gợi ý: UNIVERSE_ID hoặc PLACE_ID sai, hoặc place không thuộc universe đó." >&2 ;;
	409) echo "Gợi ý: place đang bị khóa (ví dụ đang mở Team Create). Thử lại sau." >&2 ;;
	429) echo "Gợi ý: gọi quá nhiều lần, đợi vài phút rồi thử lại." >&2 ;;
	esac
	die "xuất bản thất bại"
fi

VERSION="$(sed -n 's/.*"versionNumber"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' "$RESPONSE_FILE")"
echo "==> Thành công. Phiên bản place: ${VERSION:-?} ($VERSION_TYPE)"
echo "Link game: https://www.roblox.com/games/${PLACE_ID}"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
	{
		echo "### Đã xuất bản lên Roblox"
		echo "- Phiên bản: ${VERSION:-?} ($VERSION_TYPE)"
		echo "- Link: https://www.roblox.com/games/${PLACE_ID}"
	} >>"$GITHUB_STEP_SUMMARY"
fi
