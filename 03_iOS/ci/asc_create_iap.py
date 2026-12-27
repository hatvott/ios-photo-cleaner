#!/usr/bin/env python3
"""Tạo sản phẩm IAP từ Products.storekit lên App Store Connect (idempotent). Khóa đọc từ env, không in ra."""
import json, os, sys, time, urllib.request, urllib.error, urllib.parse
import jwt  # pyjwt[crypto]

BUNDLE = os.environ.get("BUNDLE_ID", "com.vhs.picgon")
KEY_ID, ISSUER, KEY = os.environ["KEY_ID"], os.environ["ISSUER"], os.environ["KEY_P8"]
STOREKIT = sys.argv[1]
BASE = "https://api.appstoreconnect.apple.com"

def token():
    return jwt.encode({"iss": ISSUER, "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                      KEY, algorithm="ES256", headers={"kid": KEY_ID})

def call(method, path, body=None):
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        print(f"HTTP {e.code} {method} {path}: {e.read().decode()[:1200]}")
        return None

apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE)
if not apps or not apps["data"]:
    sys.exit("Không thấy app " + BUNDLE)
app_id = apps["data"][0]["id"]
print("app", app_id)

existing = {}
r = call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200")
for d in (r or {}).get("data", []):
    existing[d["attributes"]["productId"]] = d["id"]

LOC = {"en_US": "en-US", "vi": "vi"}
fail = 0
for p in json.load(open(STOREKIT))["products"]:
    pid = p["productID"]
    iid = existing.get(pid)
    if not iid:
        r = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases",
            "attributes": {"name": p["referenceName"], "productId": pid,
                           "inAppPurchaseType": "NON_CONSUMABLE" if p["type"] == "NonConsumable" else "CONSUMABLE",
                           "reviewNote": "Optional purchase; no account needed. Premium unlocks cleaning features.", "familySharable": False},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
        if not r: fail += 1; continue
        iid = r["data"]["id"]
    have = {d["attributes"]["locale"] for d in (call("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations") or {}).get("data", [])}
    for l in p["localizations"]:
        loc = LOC.get(l["locale"], l["locale"])
        if loc in have: continue
        if call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
            "attributes": {"locale": loc, "name": l["displayName"], "description": l["description"][:55]},
            "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iid}}}}}) is None:
            fail += 1
    print(pid, "->", iid)
    # giá USD
    want = p["displayPrice"]
    pp = call("GET", f"/v2/inAppPurchases/{iid}/pricePoints?filter[territory]=USA&limit=200")
    pt = next((x for x in (pp or {}).get("data", []) if abs(float(x["attributes"]["customerPrice"]) - float(want)) < 0.001), None)
    if not pt:
        print("Không có mức giá", want, pid); fail += 1; continue
    r = call("POST", "/v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules",
        "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}},
                          "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                          "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
        "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None},
                      "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": pt["id"]}}}}]})
    if r is None: fail += 1
sys.exit(1 if fail else 0)
