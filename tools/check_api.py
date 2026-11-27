import json
import pixellab_client as p

print("balance:", str(p.request("/balance"))[:500])
s = json.load(open("openapi.json", encoding="utf-8"))
for ep in ["/animate-with-text-v3", "/animate-character", "/characters/animations"]:
    if ep not in s["paths"]:
        continue
    op = s["paths"][ep]["post"]
    print("\n===", ep, "===")
    print("desc:", op.get("description", "")[:250])
    rb = op.get("requestBody", {}).get("content", {}).get("application/json", {}).get("schema", {})
    ref = rb.get("$ref", "")
    print("schema:", ref)
    if ref:
        name = ref.split("/")[-1]
        comp = s["components"]["schemas"].get(name, {})
        print("required:", comp.get("required"))
        print("props:", list(comp.get("properties", {}).keys()))
