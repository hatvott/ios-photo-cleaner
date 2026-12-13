#!/usr/bin/env bash
# Bắt nhật ký hệ thống iPhone (qua USB) khi bấm xin quyền ảnh, để thấy lý do tccd không hiện hộp thoại.
# Cần: Apple Mobile Device Service (có sẵn khi cài Sideloadly/iTunes), pymobiledevice3 trong venv D:/tmp_ipa_check/pmd.
# Cách dùng: bash 04_Do_luong/bat_log_quyen_anh.sh [số phút chờ máy] [số phút ghi]
PMD="D:/tmp_ipa_check/pmd/Scripts/pymobiledevice3.exe"
WAIT_MIN=${1:-110}
REC_MIN=${2:-12}
OUT_DIR="D:/1.OSP/22.iOS_Photo_Cleaner/output/2026-12/log_quyen_anh"
mkdir -p "$OUT_DIR"
STAMP=$(date +%Y%m%d_%H%M)
RAW="$OUT_DIR/syslog_raw_$STAMP.txt"
FIL="$OUT_DIR/log_quyen_anh_$STAMP.txt"

echo "Chờ iPhone cắm USB (tối đa $WAIT_MIN phút)..."
end=$(( $(date +%s) + WAIT_MIN*60 ))
while :; do
  devs=$("$PMD" usbmux list 2>/dev/null | grep -c "Identifier")
  [ "${devs:-0}" -gt 0 ] && break
  [ $(date +%s) -ge $end ] && { echo "Hết giờ chờ, không thấy iPhone."; exit 2; }
  sleep 10
done
"$PMD" usbmux list > "$OUT_DIR/thiet_bi_$STAMP.json" 2>&1
echo "Đã thấy iPhone. Ghi nhật ký $REC_MIN phút vào $RAW"
timeout $((REC_MIN*60)) "$PMD" syslog live -o "$RAW" > /dev/null 2>"$OUT_DIR/loi_$STAMP.txt"
[ -f "$RAW" ] || { echo "Không ghi được nhật ký, xem $OUT_DIR/loi_$STAMP.txt"; exit 3; }
grep -aiE "tccd|kTCCService|TCCAccess|PhotoCleaner|photocleaner|photolibraryd|assetsd.*(auth|access)|PHPhotoLibrary|requestAuthorization" "$RAW" > "$FIL"
echo "Xong. Dòng lọc: $(wc -l < "$FIL") -> $FIL"
