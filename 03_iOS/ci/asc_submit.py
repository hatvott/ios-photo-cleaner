#!/usr/bin/env python3
"""Nộp duyệt bản App Store: điền phân loại độ tuổi còn trống (không có nội dung nhạy cảm), gắn build VALID mới nhất,
tạo reviewSubmission và nộp. Khóa đọc từ env KEY_ID, ISSUER, KEY_P8. Chỉ chạy khi chủ máy yêu cầu nộp."""
import json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE = os.environ.get("BUNDLE_ID", "com.vhs.picgon")
KEY_ID, ISSUER, KEY = os.environ["KEY_ID"], os.environ["ISSUER"], os.environ["KEY_P8"]
BASE = "https://api.appstoreconnect.apple.com"

def call(method, path, body=None, must=True):
    tok = jwt.encode({"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                     KEY, algorithm="ES256", headers={"kid": KEY_ID})
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read(); return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code} {method} {path}: {e.read().decode()[:1500]}")
        if must: sys.exit(1)
        return None

app = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE)["data"][0]["id"]
vers = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
for v in vers: print("version", v["attributes"]["versionString"], v["attributes"]["appStoreState"])
ver = next(v for v in vers if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED"))
vid = ver["id"]

# 1. Phân loại độ tuổi: chỉ điền trường còn trống, mọi mục nhạy cảm = không có
infos = call("GET", f"/v1/apps/{app}/appInfos")["data"]
info = next((i for i in infos if i["attributes"].get("state") in ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED", "REJECTED")), infos[0])
ard = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration")["data"]
attrs = ard["attributes"]
SKIP = ("developerAgeRatingInfoUrl", "gracRatingClassificationNumber", "kidsAgeBand", "koreaAgeRatingOverride", "ageRatingOverride", "ageRatingOverrideV2")
fill = {k: "NONE" for k, v in attrs.items() if v is None and k not in SKIP}
print("age rating ban đầu để trống:", sorted(fill))
import re
for _ in range(12):  # tự sửa kiểu dữ liệu theo phản hồi của Apple
    if not fill: break
    r = call("PATCH", f"/v1/ageRatingDeclarations/{ard['id']}", {"data": {"type": "ageRatingDeclarations", "id": ard["id"], "attributes": fill}}, must=False)
    if r is not None: print("age rating đã điền:", fill); break
    # call() đã in lỗi; đọc lại bằng lần gọi trực tiếp để phân loại
    tok = jwt.encode({"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"}, KEY, algorithm="ES256", headers={"kid": KEY_ID})
    req = urllib.request.Request(BASE + f"/v1/ageRatingDeclarations/{ard['id']}", method="PATCH",
        data=json.dumps({"data": {"type": "ageRatingDeclarations", "id": ard["id"], "attributes": fill}}).encode(),
        headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try: urllib.request.urlopen(req)
    except urllib.error.HTTPError as e:
        errs = json.loads(e.read()).get("errors", [])
    changed = False
    for er in errs:
        m = re.search(r"attribute '(\w+)'", er.get("detail", "")) or re.search(r"(\w+)$", er.get("source", {}).get("pointer", ""))
        if not m or m.group(1) not in fill: continue
        k, d = m.group(1), er["detail"]
        if "Expected a BOOLEAN" in d: fill[k] = False; changed = True
        else: del fill[k]; changed = True
    if not changed: sys.exit("Không tự sửa được độ tuổi")

# 1b. Giá: miễn phí (bản 1.0 free), nếu chưa đặt
sch = call("GET", f"/v1/apps/{app}/appPriceSchedule", must=False)
if not sch or not sch.get("data"):
    pts = call("GET", f"/v1/apps/{app}/appPricePoints?filter[territory]=USA&limit=200")["data"]
    free = next(x for x in pts if float(x["attributes"].get("customerPrice") or 0) == 0)
    call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {
        "app": {"data": {"type": "apps", "id": app}},
        "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
        "manualPrices": {"data": [{"type": "appPrices", "id": "${p0}"}]}}},
        "included": [{"type": "appPrices", "id": "${p0}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free["id"]}}}}]})
    print("đã đặt giá miễn phí")

# 2. Build VALID mới nhất
builds = call("GET", f"/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=5")["data"]
build = next((b for b in builds if b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]), None)
if not build: sys.exit("Chưa có build VALID")
print("build gắn:", build["attributes"]["version"])
call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
call("PATCH", f"/v1/builds/{build['id']}", {"data": {"type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}}, must=False)

# 3. Nộp duyệt
rs = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
      "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems",
      "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": rs}},
                        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
r = call("PATCH", f"/v1/reviewSubmissions/{rs}", {"data": {"type": "reviewSubmissions", "id": rs, "attributes": {"submitted": True}}})
print("Trạng thái nộp:", r["data"]["attributes"]["state"])
