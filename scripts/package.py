"""Build the distributable World of Warcraft addon archive."""
from pathlib import Path
import re
import sys
import zipfile

root = Path(__file__).resolve().parent.parent
name = "HanbamNaneunHanbang"
toc = root / f"{name}.toc"
match = re.search(r"^## Version:\s*([0-9]+\.[0-9]+\.[0-9]+)\s*$", toc.read_text(encoding="utf-8-sig"), re.M)
if not match:
    raise SystemExit("Expected a semantic version in the TOC file")
version = match.group(1)
if "--version" in sys.argv:
    print(version)
    raise SystemExit(0)
dist = root / "dist"
dist.mkdir(exist_ok=True)
archive = dist / f"{name}-v{version}.zip"
files = [toc, root / f"{name}.lua", *sorted((root / "icons").glob("*.png"))]
with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
    for file in files:
        z.write(file, f"{name}/{file.relative_to(root).as_posix()}")
print(archive)

