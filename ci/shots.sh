#!/bin/bash
# Chụp màn hình giao diện thật trên Simulator (CI, job "shots"): máy nhỏ và máy lớn, tiếng Việt, sáng và tối,
# rồi xóa thật một lượt để chụp màn chúc mừng. Chỉ dùng ảnh TỔNG HỢP, không đại diện thư viện thật.
set -u
OUT="$PWD/shots"; mkdir -p "$OUT"

python3 -m venv "$RUNNER_TEMP/venv_shots"
PY="$RUNNER_TEMP/venv_shots/bin/python"
"$PY" -m pip install --quiet pillow numpy piexif imageio-ffmpeg 2>&1 | tail -2
"$PY" -I 04_Do_luong/tao_bo_tong_hop.py --ra "$RUNNER_TEMP/anh" > "$OUT/tao_anh.log" 2>&1 || { cat "$OUT/tao_anh.log"; exit 1; }
"$PY" -I ci/gan_ngay_exif.py "$RUNNER_TEMP/anh" | tail -1
# Bộ con (khoảng 1/5) cho nhanh: đủ nhóm trùng, giống, mờ, chụp màn hình.
find "$RUNNER_TEMP/anh" -type f \( -name 'dup_00[0-7]*' -o -name 'mo_00[0-7]*' -o -name 'giong_*' -o -name 'ss_*' \) > "$OUT/bo_con.txt"
echo "So file anh nap: $(wc -l < "$OUT/bo_con.txt" | tr -d ' ')"
# 1 video tổng hợp ~75 MB (trên ngưỡng "video lớn" 50 MB): khung nhiễu để bộ mã hóa không nén nhỏ được.
FFMPEG=$("$PY" -I -c "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())")
"$FFMPEG" -loglevel error -y -f lavfi -i testsrc2=size=3840x2160:rate=30 -vf noise=alls=60:allf=t -t 10 \
  -c:v libx264 -preset ultrafast -pix_fmt yuv420p -b:v 60M -minrate 60M -maxrate 60M -bufsize 20M \
  -movflags +faststart "$RUNNER_TEMP/video_lon.mp4" || { echo "Khong tao duoc video"; exit 1; }
ls -l "$RUNNER_TEMP/video_lon.mp4"

RUNTIME=$(xcrun simctl list runtimes -j | python3 -c "import sys,json;r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS'];print(max(r,key=lambda x:[int(n) for n in x['version'].split('.')])['identifier'])")
FAIL=0

run_test() { # $1=udid $2=ten test $3=tien to anh
  ( cd 03_iOS && TEST_RUNNER_SMOKE_OUT="$OUT" TEST_RUNNER_SHOT_PREFIX="$3" TEST_RUNNER_SHOT_LANG="${SHOT_LANG:-vi}" xcodebuild test-without-building \
      -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination "id=$1" -derivedDataPath ../DerivedData \
      -only-testing:"PhotoCleanerUITests/SmokeUITests/$2" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
  ) > "$OUT/xcodebuild_$3_$2.log" 2>&1
  local code=$?
  echo "$3 $2 exit=$code" | tee -a "$OUT/ket_qua.txt"
  if [ $code -ne 0 ]; then FAIL=1; grep -E "error:|SMOKE_UI" "$OUT/xcodebuild_$3_$2.log" | head -20; fi
}

for CFG in "nho:iPhone-SE-3rd-generation" "lon:iPhone-16-Pro-Max"; do
  TAG=${CFG%%:*}; TYPE=${CFG#*:}
  UDID=$(xcrun simctl create "shots-$TAG" "com.apple.CoreSimulator.SimDeviceType.$TYPE" "$RUNTIME") || { echo "Khong tao duoc may $TYPE"; FAIL=1; continue; }
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b > /dev/null
  tr '\n' '\0' < "$OUT/bo_con.txt" | xargs -0 xcrun simctl addmedia "$UDID"
  xcrun simctl addmedia "$UDID" "$RUNNER_TEMP/video_lon.mp4"
  xcrun simctl ui "$UDID" appearance light
  run_test "$UDID" testGrantPhotosAndScan "${TAG}_cap_quyen"
  # testGrantPhotosAndScan ghi ảnh theo tên cố định: đổi tên để máy sau không ghi đè.
  for f in "$OUT"/0[0-9]_*.png; do [ -f "$f" ] && mv "$f" "$OUT/${TAG}_en_$(basename "$f")"; done
  run_test "$UDID" testScreenshots "${TAG}_sang"
  xcrun simctl ui "$UDID" appearance dark
  run_test "$UDID" testScreenshots "${TAG}_toi"
  xcrun simctl ui "$UDID" appearance light
  run_test "$UDID" testSwipeAndVideo "${TAG}_sang"
  run_test "$UDID" testDeleteShowsSuccess "${TAG}_sang"
  xcrun simctl shutdown "$UDID"
done

ls "$OUT"/*.png 2>/dev/null | wc -l
exit $FAIL
