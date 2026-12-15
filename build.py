"""Build the KCD II entry point and the ready-to-extract mod archive."""
import io
import pathlib
import zipfile
import xml.etree.ElementTree as ET
from death_tables import patches

ROOT = pathlib.Path(__file__).resolve().parent
DIST = ROOT / "dist"


def archive(files):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_STORED) as output:
        for path, data in files.items():
            entry = zipfile.ZipInfo(path, (2025, 1, 1, 0, 0, 0))
            entry.create_system = 0
            entry.external_attr = 0x20
            output.writestr(entry, data)
    return stream.getvalue()


def build(diagnostic=False):
    manifest = (ROOT / "mod.manifest").read_bytes()
    info = ET.fromstring(manifest).find("info")
    name = info.findtext("modid")
    version = info.findtext("version")
    entry = f"Scripts/Mods/{name}.lua"
    source = b"\n".join(
        (ROOT / f"src/{part}.lua").read_bytes()
        for part in ("controller", "cryengine", "transition", "runtime")
    )
    header = (
        'if FedhoriaKCD and FedhoriaKCD.loaded then return end\n'
        f'local VERSION = "{version}"\n'
        f'local DIAGNOSTIC = {str(diagnostic).lower()}\n'
    )
    pak = archive({
        entry: header.encode("ascii") + source,
        f"Scripts/Systems/{name}_boot.lua": (ROOT / "src/boot.lua").read_bytes(),
        **patches(name),
    })
    # Replacing a TEST installation must also replace its global CVar file.
    config = (ROOT / "src/test.cfg").read_bytes() if diagnostic else b"g_hitDeathReactions_disableRagdoll=0\n"
    if diagnostic:
        manifest = manifest.replace(b" - Active Ragdolls", b" - TEST")
    package = archive({
        f"{name}/mod.manifest": manifest,
        f"{name}/Data/{name}.pak": pak,
        f"{name}/mod.cfg": config,
    })
    DIST.mkdir(exist_ok=True)
    suffix = "-TEST" if diagnostic else ""
    path = DIST / f"Fedhoria-KCD-{version}{suffix}.zip"
    path.write_bytes(package)
    return path


if __name__ == "__main__":
    print(build())
    print(build(diagnostic=True))
