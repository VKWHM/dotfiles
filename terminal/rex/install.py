"""Install the repository's Rex configuration without Home Manager."""

import json
import os
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent
config = Path(os.getenv("XDG_CONFIG_HOME", Path.home() / ".config")) / "rex"
data = Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share")) / "whm-rex"
plugins = json.loads((root / "sources.json").read_text())
links = {config / name: root / name for name in ("init.lua", "whm")}
for name, source in plugins.items():
    links[config / "plugins" / name] = data / name / source["rev"]

for dest, target in links.items():
    if dest.is_symlink() and dest.resolve() == target.resolve():
        continue
    if dest.parent == config / "plugins" and dest.is_symlink() and dest.readlink().parent == target.parent:
        continue
    if os.path.lexists(dest):
        raise SystemExit(f"Existing Rex configuration at {dest}. Resolve it before installing.")

for name, source in plugins.items():
    target = links[config / "plugins" / name]
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
            checkout = Path(tmp) / "checkout"
            subprocess.run(["git", "init", "-q", checkout], check=True)
            git = ["git", "-C", str(checkout)]
            url = f"https://github.com/{source['owner']}/{source['repo']}.git"
            subprocess.run(git + ["fetch", "-q", "--depth=1", url, source["rev"]], check=True)
            subprocess.run(git + ["checkout", "-q", "--detach", source["rev"]], check=True)
            if name == "rex-fingers":
                subprocess.run(["go", "build", "-o", "bin/rex-fingers", "."], cwd=checkout, check=True)
            checkout.rename(target)

for dest, target in links.items():
    if dest.resolve() == target.resolve():
        continue
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
        link = Path(tmp) / "link"
        link.symlink_to(target)
        link.replace(dest)
