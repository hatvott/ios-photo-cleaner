#!/bin/bash
# Chạy thử app trên Simulator (CI): nạp bộ ảnh TỔNG HỢP, chạy UI test SmokeUITests bấm qua màn chào và hộp thoại
# cấp quyền ảnh của hệ thống, để app quét (-smokeAutoScan), chụp màn hình, rồi đếm dòng trong chỉ mục SQLite.
# Chỉ chứng minh app chạy và quét được trên Simulator; không đại diện thư viện ảnh thật, không đo hiệu năng iPhone.
# Lần 1-2 (run 47795932071, 47797473386): simctl privacy grant photos và ghi thẳng TCC.db đều cho auth_value=2
# trong TCC.db nhưng PHPhotoLibrary trên iOS 26.2 vẫn báo notDetermined, nên chuyển sang bấm hộp thoại bằng UI test.
set -u
OUT="$PWD/smoke"; mkdir -p "$OUT"
BID=com.hatvott.photocleaner

python3 -m venv "$RUNNER_TEMP/venv_smoke"
PY="$RUNNER_TEMP/venv_smoke/bin/python"
"$PY" -m pip install --quiet pillow numpy piexif 2>&1 | tail -2
"$PY" -I 04_Do_luong/tao_bo_tong_hop.py --ra "$OUT/anh" > "$OUT/tao_anh.log" 2>&1 || { cat "$OUT/tao_anh.log"; exit 1; }
# Ngày chụp EXIF để bước "Giống" (cửa sổ 120 giây) có nghĩa; không có thì mọi ảnh mang giờ nạp.
"$PY" -I ci/gan_ngay_exif.py "$OUT/anh" | tail -3 | tee -a "$OUT/tao_anh.log"
N_FILE=$(find "$OUT/anh" -type f \( -name '*.jpg' -o -name '*.png' \) | wc -l | tr -d ' ')
echo "So file anh nap: $N_FILE"

UDID=$(xcrun simctl list devices available -j | python3 -c "import sys,json;d=json.load(sys.stdin)['devices'];print(next(x['udid'] for v in d.values() for x in v if x['name']=='iPhone 16'))")
echo "Simulator: $UDID"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null
find "$OUT/anh" -type f \( -name '*.jpg' -o -name '*.png' \) -print0 | xargs -0 xcrun simctl addmedia "$UDID"
# Xóa app cũ (bước test thường đã cài) để hộp thoại xin quyền hiện như lần đầu.
xcrun simctl uninstall "$UDID" "$BID" 2>/dev/null || true

# UI test: TEST_RUNNER_SMOKE_OUT -> biến SMOKE_OUT trong tiến trình test (ghi ảnh chụp, ui_test.txt).
(
  cd 03_iOS && TEST_RUNNER_SMOKE_OUT="$OUT" xcodebuild test-without-building \
    -project PhotoCleaner.xcodeproj \
    -scheme PhotoCleaner \
    -destination "id=$UDID" \
    -derivedDataPath ../DerivedData \
    -resultBundlePath ../SmokeResults.xcresult \
    -only-testing:PhotoCleanerUITests/SmokeUITests/${SMOKE_TEST:-testGrantPhotosAndScan} \
    -parallel-testing-enabled NO \
    ${SMOKE_CONFIG:+-configuration $SMOKE_CONFIG} CODE_SIGNING_ALLOWED=NO
) > "$OUT/xcodebuild-smoke.log" 2>&1
UI_EXIT=$?
echo "ui_test_exit=$UI_EXIT" | tee "$OUT/ket_qua_ui_test.txt"
grep -E "Test Case|error:|SMOKE_UI|TEST (SUCCEEDED|FAILED)" "$OUT/xcodebuild-smoke.log" | tail -40 | tee -a "$OUT/ket_qua_ui_test.txt"

DB=$(find "$(xcrun simctl get_app_container "$UDID" "$BID" data 2>/dev/null)" -name index.sqlite 2>/dev/null | head -1)
{
  echo "file_nap=$N_FILE"
  # Khoảng cách feature print từ test đơn vị (FeaturePrintDistanceTests) ở bước test thường.
  grep -h "SMOKE_FP" xcodebuild-test.log 2>/dev/null | tail -4
  if [ -n "$DB" ]; then
    echo "assets=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets')"
    echo "assets_anh=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE mediaType=0')"
    echo "da_phan_tich=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE analyzedAt IS NOT NULL')"
    echo "co_featureprint=$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets WHERE featurePrint IS NOT NULL')"
  else
    echo "Khong thay index.sqlite"
  fi
  echo "-- log app (SMOKE)"
  xcrun simctl spawn "$UDID" log show --last 15m --style compact --predicate 'eventMessage CONTAINS "SMOKE"' 2>/dev/null | grep -E "SMOKE (authState|fp|nhom)|SMOKE_UI" | grep -v "cay giao dien" | tail -40
} | tee "$OUT/dem.txt"
# Khoảng cách mọi cặp (bản DEBUG ghi khi có -smokeAutoScan) để chấm theo manifest, chọn ngưỡng theo revision.
if [ -n "$DB" ]; then
  cp "$(dirname "$DB")/smoke_pairs.csv" "$OUT/" 2>/dev/null && gzip -f "$OUT/smoke_pairs.csv" && echo "smoke_pairs: da chep" || echo "smoke_pairs: khong co"
  cp "$(dirname "$DB")/smoke_groups.txt" "$OUT/" 2>/dev/null && echo "smoke_groups: da chep" || echo "smoke_groups: khong co"
fi
cp "$OUT/anh/manifest.csv" "$OUT/" 2>/dev/null || true
# Crash log nếu có
cp ~/Library/Logs/DiagnosticReports/PhotoCleaner* "$OUT/" 2>/dev/null || true
rm -rf "$OUT/anh"

# Kết luận: bước CI đỏ khi UI test lỗi hoặc app không ghi được chỉ mục (log, ảnh vẫn được lưu ở bước "Lưu log").
if [ "$UI_EXIT" -ne 0 ]; then echo "SMOKE: UI test loi (exit $UI_EXIT)"; exit 1; fi
if [ -z "$DB" ]; then echo "SMOKE: khong co index.sqlite"; exit 1; fi
if [ "$(sqlite3 "$DB" 'SELECT COUNT(*) FROM assets')" -eq 0 ]; then echo "SMOKE: chi muc 0 dong"; exit 1; fi
echo "SMOKE: dat"
