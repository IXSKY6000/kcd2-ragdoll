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


for diagnostic in (False, True):
    print("TEST" if diagnostic else "STANDARD", flush=True)
    package = build(diagnostic)
    first = package.read_bytes()
    assert build(diagnostic).read_bytes() == first
    with zipfile.ZipFile(package) as outer:
        assert outer.testzip() is None
        assert outer.namelist() == [
            "fedhoria_kcd/mod.manifest", "fedhoria_kcd/Data/fedhoria_kcd.pak", "fedhoria_kcd/mod.cfg"
        ]
        info = ET.fromstring(outer.read(outer.namelist()[0])).find("info")
        assert info.findtext("modid") == "fedhoria_kcd"
        suffix = "-TEST" if diagnostic else ""
        assert package.name == f'Fedhoria-KCD-{info.findtext("version")}{suffix}.zip'
        cfg = outer.read("fedhoria_kcd/mod.cfg").decode().strip().splitlines()
        assert cfg == (["g_hitDeathReactions_disableRagdoll=0", "g_hitDeathReactions_enable=0",
                        "wh_HitReaction_Enabled=0",
                        "wh_cs_HitReactions=0"] if diagnostic else [])
        raw = outer.read(outer.namelist()[1])
    # Simulate both installation methods and compare every resulting file.
    flat = build(diagnostic, flat=True)
    assert flat.name == "fedhoria_kcd.zip"
    assert flat.parent.name == ("test" if diagnostic else "standard")
    with tempfile.TemporaryDirectory() as tmp:
        mods = Path(tmp, "Mods")
        folder = mods / flat.stem
        with zipfile.ZipFile(flat) as direct, zipfile.ZipFile(package) as wrapped:
            assert direct.testzip() is None
            direct.extractall(folder)
            installed = {f.relative_to(mods).as_posix(): f.read_bytes()
                         for f in mods.rglob("*") if f.is_file()}
            assert installed == {key: wrapped.read(key) for key in wrapped.namelist()}
        assert ET.parse(folder / "mod.manifest").findtext("info/modid") == flat.stem
        assert (folder / "Data" / "fedhoria_kcd.pak").read_bytes() == raw
        print("Extract All -> Mods/fedhoria_kcd/mod.manifest OK", flush=True)
    with zipfile.ZipFile(io.BytesIO(raw)) as inner:
        assert inner.testzip() is None
        # KCD II 1.5.6 failed before Lua startup with the old database patches.
        assert inner.namelist() == [
            "Scripts/Mods/fedhoria_kcd.lua", "Scripts/Systems/fedhoria_kcd_boot.lua"
        ]
        assert all(f.compress_type == zipfile.ZIP_STORED for f in inner.infolist())
        assert not any(name.lower().startswith("libs/tables/") for name in inner.namelist())
        print("Lua-only PAK, no database overrides", flush=True)
        code = inner.read(inner.namelist()[0])
        boot = inner.read(inner.namelist()[1])
    print("ZIP, manifest, uncompressed PAK, entry point and reproducibility OK", flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        entry = Path(tmp, "fedhoria_kcd.lua")
        entry.write_bytes(code)
        fallback = Path(tmp, "boot.lua")
        fallback.write_bytes(boot)
        executable = sys.argv[1] if len(sys.argv)>1 else "lua5.1"
        subprocess.run([executable, str(ROOT/"tests/check.lua"), str(entry), str(fallback), str(diagnostic), str(ROOT/"tests/engine.lua")], check=True)
