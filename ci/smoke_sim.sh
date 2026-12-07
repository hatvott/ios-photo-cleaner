#!/bin/bash
# Chạy thử app trên Simulator (CI): nạp bộ ảnh TỔNG HỢP, cấp quyền ảnh, mở app với -smokeAutoScan,
# chụp màn hình, đếm dòng trong chỉ mục SQLite. Chỉ chứng minh app chạy và quét được trên Simulator;
# không đại diện thư viện ảnh thật, không đo hiệu năng iPhone.
set -u
OUT="$PWD/smoke"; mkdir -p "$OUT"
APP="$PWD/DerivedData/Build/Products/Debug-iphonesimulator/PhotoCleaner.app"
BID=com.hatvott.photocleaner

python3 -m venv "$RUNNER_TEMP/venv_smoke"
PY="$RUNNER_TEMP/venv_smoke/bin/python"
"$PY" -m pip install --quiet pillow numpy 2>&1 | tail -2
"$PY" -I 04_Do_luong/tao_bo_tong_hop.py --ra "$OUT/anh" > "$OUT/tao_anh.log" 2>&1 || { cat "$OUT/tao_anh.log"; exit 1; }
N_FILE=$(find "$OUT/anh" -type f \( -name '*.jpg' -o -name '*.png' \) | wc -l | tr -d ' ')
echo "So file anh nap: $N_FILE"

UDID=$(xcrun simctl list devices available -j | python3 -c "import sys,json;d=json.load(sys.stdin)['devices'];print(next(x['udid'] for v in d.values() for x in v if x['name']=='iPhone 16'))")
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null
find "$OUT/anh" -type f \( -name '*.jpg' -o -name '*.png' \) -print0 | xargs -0 xcrun simctl addmedia "$UDID"
xcrun simctl privacy "$UDID" grant photos "$BID" || true   # cấp trước khi cài (lần 1 cấp sau khi cài vẫn hiện màn chào)
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant photos "$BID"
TCC="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/TCC/TCC.db"
tcc_dump() { echo "-- TCC ($1)"; sqlite3 "$TCC" "SELECT service,client,auth_value,auth_reason FROM access WHERE client LIKE '%photocleaner%'" 2>&1; }
app_log() { xcrun simctl spawn "$UDID" log show --last 3m --style compact --predicate 'eventMessage CONTAINS "SMOKE"' 2>/dev/null | grep SMOKE | tail -3; }
co_db() { find "$(xcrun simctl get_app_container "$UDID" "$BID" data)" -name index.sqlite 2>/dev/null | head -1; }

xcrun simctl launch "$UDID" "$BID" -smokeAutoScan
sleep 10; xcrun simctl io "$UDID" screenshot "$OUT/01_sau_10s.png"
{ tcc_dump "sau simctl privacy"; app_log; } | tee "$OUT/quyen.txt"

if ! app_log | grep -q "hasAccess=true"; then
  # Cách 2: ghi thẳng quyền đầy đủ (auth_value=2) vào TCC.db của Simulator, khởi động lại Simulator rồi mở lại app.
  echo "Chua co quyen anh, thu ghi TCC.db" | tee -a "$OUT/quyen.txt"
  xcrun simctl terminate "$UDID" "$BID" || true
  xcrun simctl shutdown "$UDID"
  sqlite3 "$TCC" "DELETE FROM access WHERE service='kTCCServicePhotos' AND client='$BID'; INSERT INTO access (service,client,client_type,auth_value,auth_reason,auth_version,flags,last_modified) VALUES ('kTCCServicePhotos','$BID',0,2,2,1,0,CAST(strftime('%s','now') AS INTEGER));" 2>&1 | tee -a "$OUT/quyen.txt"
  xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b > /dev/null
  xcrun simctl launch "$UDID" "$BID" -smokeAutoScan
  sleep 10; xcrun simctl io "$UDID" screenshot "$OUT/01b_sau_ghi_tcc.png"
  { tcc_dump "sau ghi TCC.db"; app_log; } | tee -a "$OUT/quyen.txt"
fi
sleep 50; xcrun simctl io "$UDID" screenshot "$OUT/02_sau_60s.png"
sleep 60; xcrun simctl io "$UDID" screenshot "$OUT/03_sau_120s.png"

DB=$(co_db)
{
  echo "file_nap=$N_FILE"
  if [ -n "$DB" ]; then
    echo "assets=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets')"
    echo "assets_anh=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE mediaType=0')"
    echo "da_phan_tich=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE analyzedAt IS NOT NULL')"
    echo "co_featureprint=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE featurePrint IS NOT NULL')"
  else
    echo "Khong thay index.sqlite"
  fi
  # App đang chạy hay đã thoát (crash)
  xcrun simctl spawn "$UDID" launchctl list | grep -i photocleaner || echo "app_khong_con_chay"
} | tee "$OUT/dem.txt"
# Crash log nếu có
cp ~/Library/Logs/DiagnosticReports/PhotoCleaner* "$OUT/" 2>/dev/null || true
rm -rf "$OUT/anh"
