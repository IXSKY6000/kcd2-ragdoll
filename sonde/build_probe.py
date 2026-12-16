"""Build the standalone probe without rebuilding or replacing Fedhoria KCD."""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from build import archive, DIST


def build_probe():
    manifest = (HERE / "mod.manifest").read_bytes()
    info = ET.fromstring(manifest).find("info")
    name = info.findtext("modid")
    version = info.findtext("version")
    entry = f"Scripts/Mods/{name}.lua"
    boot = (f'if not FedhoriaSonde and Script and Script.ReloadScript then\n'
            f'    Script.ReloadScript("{entry}")\nend\n')
    pak = archive({
        entry: (HERE / "probe.lua").read_bytes(),
        f"Scripts/Systems/{name}_boot.lua": boot.encode("ascii"),
    })
    path = DIST / "sonde" / version / f"{name}.zip"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(archive({"mod.manifest": manifest, f"Data/{name}.pak": pak}))
    return path


if __name__ == "__main__":
    print(build_probe())
