"""Verify the shipped probe archive and run API doubles on its exact Lua."""
from build_probe import build_probe, HERE
import io
import subprocess
import sys
import tempfile
import zipfile

path = build_probe()
raw = path.read_bytes()
assert build_probe().read_bytes() == raw
assert path.stem == "fedhoria_sonde"
with zipfile.ZipFile(path) as download:
    assert download.testzip() is None
    assert download.namelist() == ["mod.manifest", "Data/fedhoria_sonde.pak"]
    assert download.read("mod.manifest") == (HERE / "mod.manifest").read_bytes()
    pak = download.read("Data/fedhoria_sonde.pak")
with tempfile.TemporaryDirectory() as work, zipfile.ZipFile(io.BytesIO(pak)) as game:
    assert game.testzip() is None
    assert game.namelist() == ["Scripts/Mods/fedhoria_sonde.lua", "Scripts/Systems/fedhoria_sonde_boot.lua"]
    assert all(f.compress_type == zipfile.ZIP_STORED for f in game.infolist())
    script = game.read(game.namelist()[0])
    assert script == (HERE / "probe.lua").read_bytes()
    for word in (b"Physicalize", b"SetCVar", b"AddImpulse", b"SpawnEntity", b"SetVelocity", b"OnHit"):
        assert word not in script
    files = [game.extract(name, work) for name in game.namelist()]
    subprocess.run([sys.argv[1] if len(sys.argv)>1 else "lua5.1", HERE / "check.lua", *files], check=True)
