"""Build the YaJarvis installation archive with only the runtime files."""
import json
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile
from tools.update_tlds import check_manifest

root = Path(__file__).resolve().parent
manifest = json.loads((root / "plugin.json").read_text(encoding="utf-8"))
check_manifest(manifest)
if manifest["kind"] != "lua" or manifest["main"] != "main.lua":
    raise ValueError("Expected a Lua plugin with main.lua as entry point")

source = (root / "main.lua").read_text(encoding="utf-8")
found = re.search(r'^local VERSION="([^"]+)"', source, re.MULTILINE)
if not found:
    raise ValueError("main.lua must define local VERSION=\"...\"")
if found.group(1) != manifest["version"]:
    raise ValueError(
        f"Version mismatch: plugin.json has {manifest['version']}, "
        f"main.lua VERSION is {found.group(1)}"
    )

archive = root / "dist" / "jarvis-plugin.zip"
archive.parent.mkdir(exist_ok=True)
with ZipFile(archive, "w", ZIP_DEFLATED) as out:
    for name in ("plugin.json", "main.lua"):
        out.write(root / name, name)
print(archive)
