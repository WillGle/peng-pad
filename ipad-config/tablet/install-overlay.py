#!/usr/bin/env python3
"""Install the tablet session into a mounted Arch v3 filesystem."""
import os
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def install(source_dir, root):
    home = root / "home/tablet"
    uid, gid = home.stat().st_uid, home.stat().st_gid

    def copy(source, destination, mode, owner=(0, 0)):
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source_dir / source, destination)
        destination.chmod(mode)
        os.chown(destination, *owner)

    copy("ipad-work-shell", root / "usr/libexec/ipad-work/ipad-work-shell", 0o755)
    copy("autostart", home / ".config/labwc/autostart", 0o755, (uid, gid))
    copy("ipad-work-firefox.js", root / "usr/lib/firefox/defaults/pref/ipad-work.js", 0o644)
    copy("mimeapps.list", root / "etc/xdg/mimeapps.list", 0o644)

    for name in ("Documents", "Downloads", "Pictures"):
        folder = home / name
        folder.mkdir(exist_ok=True)
        os.chown(folder, uid, gid)

    template = home / ".config/ipad-work/rc.template.xml"
    parser = ET.XMLParser(target=ET.TreeBuilder(insert_comments=True))
    config = ET.parse(template, parser=parser)
    rules = ET.parse(source_dir / "labwc-window-rules.xml")
    for section in rules.getroot():
        target = config.getroot().find(section.tag)
        for addition in section:
            key = "key" if addition.tag == "keybind" else "identifier"
            for current in target.findall(addition.tag):
                if current.get(key) == addition.get(key):
                    target.remove(current)
            target.append(addition)
    ET.indent(config, space="  ")
    config.write(template, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    install(Path(__file__).resolve().parent, Path(sys.argv[1]).resolve())
