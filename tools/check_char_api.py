import json
s = json.load(open(r"D:\bomberman clone\game\tools\openapi.json", encoding="utf-8"))
for ep in ["/create-character-v3", "/generate-8-rotations-v3"]:
    op = s["paths"][ep]["post"]
    rb = op.get("requestBody", {}).get("content", {}).get("application/json", {}).get("schema", {})
    ref = rb.get("$ref", "")
    print("===", ep, "===")
    print("desc:", op.get("description", "")[:300])
    print("schema:", ref)
    if ref:
        name = ref.split("/")[-1]
        c = s["components"]["schemas"].get(name, {})
        print("required:", c.get("required"))
        for k, v in c.get("properties", {}).items():
            print("  ", k, "->", str(v)[:140])
