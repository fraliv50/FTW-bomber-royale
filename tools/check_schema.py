import json
s = json.load(open("openapi.json", encoding="utf-8"))
schemas = s["components"]["schemas"]
for name in ["CreateImagePixfluxRequest", "ImageSize", "Base64Image", "Detail"]:
    if name in schemas:
        c = schemas[name]
        print("\n===", name, "===")
        print("required:", c.get("required"))
        for k, v in c.get("properties", {}).items():
            print(" ", k, "->", str(v)[:180])
