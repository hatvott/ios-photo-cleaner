#!/usr/bin/env python3
"""Mời tester nội bộ TestFlight: tạo nhóm nội bộ, thêm người dùng ASC theo email, gắn build mới nhất. Khóa đọc từ env."""
import json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE = os.environ.get("BUNDLE_ID", "com.vhs.picgon")
EMAILS = [e.strip().lower() for e in sys.argv[1].split(",") if e.strip()]
KEY_ID, ISSUER, KEY = os.environ["KEY_ID"], os.environ["ISSUER"], os.environ["KEY_P8"]
BASE = "https://api.appstoreconnect.apple.com"

def call(method, path, body=None):
    tok = jwt.encode({"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                     KEY, algorithm="ES256", headers={"kid": KEY_ID})
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code} {method} {path}: {e.read().decode()[:800]}")
        return None

app_id = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE)["data"][0]["id"]
builds = call("GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=5")["data"]
for b in builds:
    print("build", b["attributes"]["version"], b["attributes"]["processingState"], "expired" if b["attributes"]["expired"] else "")
build = next((b for b in builds if b["attributes"]["processingState"] == "VALID" and not b["attributes"]["expired"]), None)
if not build: sys.exit("Chưa có build VALID (Apple còn xử lý)")
bid = build["id"]

groups = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=50")["data"]
g = next((x for x in groups if x["attributes"]["isInternalGroup"]), None)
if not g:
    g = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "Internal", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
gid = g["id"]
print("group", gid)

users = call("GET", "/v1/users?limit=200")["data"]
for EMAIL in EMAILS:
    uu = next((x for x in users if x["attributes"].get("username", "").lower() == EMAIL), None)
    if uu and not uu["attributes"].get("allAppsVisible"):
        r = call("POST", f"/v1/users/{uu['id']}/relationships/visibleApps", {"data": [{"type": "apps", "id": app_id}]})
        print("cấp quyền thấy app cho", EMAIL, ":", "OK" if r is not None else "lỗi")
    u = next((x for x in users if x["attributes"].get("username", "").lower() == EMAIL), None)
    if not u:
        print("không phải người dùng ASC:", EMAIL); continue
    r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {"email": EMAIL,
        "firstName": u["attributes"].get("firstName", ""), "lastName": u["attributes"].get("lastName", "")},
        "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": gid}]}}}})
    print("tester", EMAIL, ":", "đã thêm" if r else "lỗi/đã có")
r = call("POST", f"/v1/builds/{bid}/relationships/betaGroups", {"data": [{"type": "betaGroups", "id": gid}]})
print("gắn build vào nhóm:", "OK" if r is not None else "lỗi/đã có")

# chẩn đoán + thêm tester có sẵn vào nhóm
bt = call("GET", f"/v1/betaTesters?filter[apps]={app_id}&limit=100") or {"data": []}
for t in bt["data"]:
    a = t["attributes"]
    print("betaTester", a.get("email"), a.get("state"), a.get("inviteType"), t["id"])
    if a.get("email", "").lower() in EMAILS:
        r = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": t["id"]}]})
        print("  thêm vào nhóm:", "OK" if r is not None else "lỗi/đã có")
gt = call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=100") or {"data": []}
print("trong nhóm:", [t["attributes"].get("email") for t in gt["data"]])
for x in users:
    a = x["attributes"]
    print("user", a.get("username"), a.get("roles"), "allApps", a.get("allAppsVisible"), "prov", a.get("provisioningAllowed"))
