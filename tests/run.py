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
        cfg = outer.read("fedhoria_kcd/mod.cfg").decode().splitlines()
        assert cfg[0] == "g_hitDeathReactions_disableRagdoll=0"
        assert cfg[1:] == (["g_hitDeathReactions_enable=0", "wh_HitReaction_Enabled=0",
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
        tables = ("hit_reaction", "actor_anim_action")
        paths = [f"Libs/Tables/action/{t}__fedhoria_kcd.xml" for t in tables]
        assert inner.namelist() == ["Scripts/Mods/fedhoria_kcd.lua", "Scripts/Systems/fedhoria_kcd_boot.lua", *paths]
        assert all(f.compress_type == zipfile.ZIP_STORED for f in inner.infolist())
        ids = []
        for path, table in zip(paths, tables):
            db = ET.fromstring(inner.read(path))
            assert db.tag == "database" and db.get("name") == "barbora"
            rows = db.find(table + "s")
            assert rows.get("version") == "2" and len(rows) == 76
            ids.append({row.get("mn_fragment_guid") for row in rows})
            assert len(ids[-1]) == 76 and None not in ids[-1]
            assert sum(row.get("actor_class_hash") == "1578932418" for row in rows) == 51
            assert sum(row.get("actor_class_hash") == "-116224680" for row in rows) == 25
            for row in rows:
                assert row.tag == table and row.get("mn_fragment_id") == "HitDeath"
                assert row.get("player") == row.get("mounted") == "false"
                assert row.get("mn_tags") == "ragdoll" and row.get("mn_option_index") == "0"
                assert row.get("animation_duration") == "0"
                if table == "hit_reaction":
                    assert row.get("hitreaction_type_id") == "5" and row.get("hasRagdoll") == "true"
                    assert row.get("animation_id") == "0"
                else:
                    assert row.get("fade_in") == "0"
                    assert row.get("relative_movement") == "0;0;0;0;0;0;1"
        assert ids[0] == ids[1]
        print("76 matching NPC death overrides, both tables OK", flush=True)
        code = inner.read(inner.namelist()[0])
        boot = inner.read(inner.namelist()[1])
    print("ZIP, manifest, uncompressed PAK, entry point and reproducibility OK", flush=True)
    with tempfile.TemporaryDirectory() as tmp:
        entry = Path(tmp, "fedhoria_kcd.lua")
        entry.write_bytes(code)
        fallback = Path(tmp, "boot.lua")
        fallback.write_bytes(boot)
        executable = sys.argv[1] if len(sys.argv)>1 else "lua5.1"
        subprocess.run([executable, str(ROOT/"tests/check.lua"), str(entry), str(fallback), str(diagnostic)], check=True)
