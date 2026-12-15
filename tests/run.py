"""Unpack the distribution, validate both archives and exercise their exact Lua."""
from pathlib import Path
import io
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build import ROOT, build

package = build()
first = package.read_bytes()
assert build().read_bytes() == first
with zipfile.ZipFile(package) as outer:
    assert outer.testzip() is None
    assert outer.namelist() == [
        "fedhoria_kcd/mod.manifest", "fedhoria_kcd/Data/fedhoria_kcd.pak"
    ]
    info = ET.fromstring(outer.read(outer.namelist()[0])).find("info")
    assert info.findtext("modid") == "fedhoria_kcd"
    assert package.name == f'Fedhoria-KCD-{info.findtext("version")}.zip'
    raw = outer.read(outer.namelist()[1])
with zipfile.ZipFile(io.BytesIO(raw)) as inner:
    assert inner.testzip() is None
    assert inner.namelist() == ["Scripts/Mods/fedhoria_kcd.lua"]
    assert inner.infolist()[0].compress_type == zipfile.ZIP_STORED
    code = inner.read(inner.namelist()[0])
print("ZIP, manifest, uncompressed PAK, entry point and reproducibility OK", flush=True)
with tempfile.TemporaryDirectory() as tmp:
    entry = Path(tmp, "fedhoria_kcd.lua")
    entry.write_bytes(code)
    executable = sys.argv[1] if len(sys.argv)>1 else "lua5.1"
    subprocess.run([executable, str(ROOT/"tests/check.lua"), str(entry)], check=True)
