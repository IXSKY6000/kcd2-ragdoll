"""Build the KCD II entry point and the ready-to-extract mod archive."""
import io
import pathlib
import zipfile
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent
DIST = ROOT / "dist"
# Give each release its own permanent, easy-to-read in-game identifier.
RELEASE_WORDS = {"0.4.0": "TOMATE", "0.5.0": "POIVRON", "0.6.0": "KIWI", "0.6.1": "MANGUE", "0.6.2": "ANANAS", "0.7.0": "CERISE", "0.8.0": "CITRON", "0.9.0": "POIRE", "0.10.0": "PRUNE", "0.11.0": "MELON", "0.12.0": "PAPAYE", "0.13.0": "FIGUE", "0.14.0": "ABRICOT", "0.15.0": "COCO", "0.16.0": "LITCHI", "0.17.0": "PECHE", "0.18.0": "CASSIS", "0.19.0": "RAISIN", "0.20.0": "GOYAVE", "0.21.0": "POMME", "0.22.0": "BANANE", "0.23.0": "PASTEQUE", "0.24.0": "NECTARINE", "0.25.0": "FRAMBOISE", "0.26.0": "MYRTILLE", "0.27.0": "MIRABELLE", "0.28.0": "CLEMENTINE"}


def archive(files):
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w", compression=zipfile.ZIP_STORED) as output:
        for path, data in files.items():
            entry = zipfile.ZipInfo(path, (2025, 1, 1, 0, 0, 0))
            entry.create_system = 0
            entry.external_attr = 0x20
            output.writestr(entry, data)
    return stream.getvalue()


def build(diagnostic=False, *, flat=False):
    manifest = (ROOT / "mod.manifest").read_bytes()
    info = ET.fromstring(manifest).find("info")
    name = info.findtext("modid")
    version = info.findtext("version")
    if len(set(RELEASE_WORDS.values())) != len(RELEASE_WORDS):
        raise ValueError("Each release needs a unique word")
    word = RELEASE_WORDS[version]
    entry = f"Scripts/Mods/{name}.lua"
    source = b"\n".join(
        (ROOT / f"src/{part}.lua").read_bytes()
        for part in ("settings", "cryengine", "transition", "proxy", "launch", "sweep", "impulse", "kit", "ranged", "projectile", "contact", "carry", "runtime")
    )
    header = (
        'if FedhoriaKCD and FedhoriaKCD.loaded then return end\n'
        f'local VERSION = "{version}"\n'
        f'local CODENAME = "{word}"\n'
        f'local DIAGNOSTIC = {str(diagnostic).lower()}\n'
    )
    pak = archive({
        entry: header.encode("ascii") + source,
        f"Scripts/Systems/{name}_boot.lua": (ROOT / "src/boot.lua").read_bytes(),
    })
    # Replacing a TEST installation must also replace its global CVar file.
    config = (ROOT / "src/test.cfg").read_bytes() if diagnostic else b"\n"
    if diagnostic:
        manifest = manifest.replace(b" - Contacts", b" - TEST")
    files = {"mod.manifest": manifest, f"Data/{name}.pak": pak, "mod.cfg": config}
    if flat:
        # "Extract All" supplies the mod directory using the ZIP basename.
        edition = "test" if diagnostic else "standard"
        path = DIST / version / edition / f"{name}.zip"
    else:
        suffix = "-TEST" if diagnostic else ""
        path = DIST / f"Fedhoria-KCD-{version}{suffix}.zip"
        files = {f"{name}/{key}": data for key, data in files.items()}
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(archive(files))
    return path


if __name__ == "__main__":
    for diagnostic in (False, True):
        print(build(diagnostic))
        print(build(diagnostic, flat=True))
