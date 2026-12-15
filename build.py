"""Build the YaJarvis installation archive with only the runtime files."""
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

root = Path(__file__).resolve().parent
manifest = json.loads((root / "plugin.json").read_text(encoding="utf-8"))
if manifest["kind"] != "lua" or manifest["main"] != "main.lua":
    raise ValueError("Expected a Lua plugin with main.lua as entry point")
archive = root / "dist" / "jarvis-plugin.zip"
archive.parent.mkdir(exist_ok=True)
with ZipFile(archive, "w", ZIP_DEFLATED) as out:
    for name in ("plugin.json", "main.lua"):
        out.write(root / name, name)
print(archive)