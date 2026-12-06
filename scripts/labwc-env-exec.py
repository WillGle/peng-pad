#!/usr/bin/env python3
"""Exec labwc with the environment of a previous labwc and a chosen renderer.

Usage (on the iPad, as tablet):
  python3 labwc-env-exec.py ENVIRON_FILE pixman|gles2|vulkan [-m]

ENVIRON_FILE is a copy of /proc/<old-labwc>/environ (NUL-separated). The file
is read before the old labwc is killed, so the new one gets seat/DRM/session
variables without guessing them. QSG_RENDER_TIMING is enabled so the shell
started by labwc's autostart writes frame timing to omarchy-shell.log.
"""
import os
import sys

if len(sys.argv) < 3:
    raise SystemExit("usage: labwc-env-exec.py ENVIRON_FILE RENDERER [args...]")

envfile, renderer = sys.argv[1], sys.argv[2]
args = sys.argv[3:] or ["-m"]

env = {}
with open(envfile, "rb") as handle:
    for item in handle.read().split(b"\0"):
        if b"=" not in item:
            continue
        key, value = item.split(b"=", 1)
        env[key.decode("utf-8", "surrogateescape")] = value.decode("utf-8", "surrogateescape")

env["WLR_RENDERER"] = renderer
env["QSG_RENDER_TIMING"] = "1"
test_config_home = os.environ.get("LABWC_TEST_CONFIG_HOME")
if test_config_home:
    env["XDG_CONFIG_HOME"] = test_config_home
env["QT_LOGGING_RULES"] = "qt.scenegraph.time.*=true"
env["QT_MESSAGE_PATTERN"] = "%{time boot} %{message}"

if renderer == "pixman":
    env["LIBGL_ALWAYS_SOFTWARE"] = "1"
    env["QT_QUICK_BACKEND"] = "software"
    for key in ("MESA_LOADER_DRIVER_OVERRIDE", "PVR_I_WANT_A_BROKEN_VULKAN_DRIVER", "GSK_RENDERER"):
        env.pop(key, None)
elif renderer == "gles2":
    env.pop("LIBGL_ALWAYS_SOFTWARE", None)
    env.pop("QT_QUICK_BACKEND", None)
    env["MESA_LOADER_DRIVER_OVERRIDE"] = "zink"
    env["PVR_I_WANT_A_BROKEN_VULKAN_DRIVER"] = "1"
    env["GSK_RENDERER"] = "vulkan"
elif renderer == "vulkan":
    env.pop("LIBGL_ALWAYS_SOFTWARE", None)
    env.pop("QT_QUICK_BACKEND", None)
    env["PVR_I_WANT_A_BROKEN_VULKAN_DRIVER"] = "1"

os.execve("/usr/bin/labwc", ["labwc"] + args, env)
