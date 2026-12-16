# Debug scripts — read-only

Each script answers one question. You can run them any time, even while the pipeline holds its lock. They never take `state/pipeline.lock`. They never write `state/` or `logs/`. They never change udev, drivers, or the USB gadget. They never run a pipeline stage.

## Pick by question

| Question | Script |
| --- | --- |
| Stage map and read-only boot preflight | `./debug/preflight.sh` |
| Checkpoint, gates, host changes, history | `./debug/state.sh` |
| Install readiness: gates, secrets, rollback, next command | `./debug/install.sh` |
| Kernel, autoprobe, MFi, NBD, stray processes | `./debug/host.sh` |
| Rule 70/71 in `/run/udev` and `/etc/udev`, node permissions | `./debug/udev.sh` |
| Which mode is the iPad in (`1227`, `1281`, `12ab`, `1014`)? | `./debug/usb.sh` |
| Exactly one DFU `1227`, writable node, MFi bound? | `./debug/dfu.sh` |
| Is `1014` set up: `bConfigurationValue`, `cdc_ncm`, host IP? | `./debug/gadget.sh` |
| Host link, route, ping (does not add addresses) | `./debug/net.sh` |
| Guest alive: root device, block devices, systemd | `./debug/guest.sh` |
| Lock, engine, Orchard/installer/restore processes, tmux | `./debug/processes.sh` |
| Image, size, expected SHA (`--hash` hashes it for real) | `./debug/image.sh` |
| Newest pipeline, stage, and installer logs | `./debug/logs.sh` |
| IPSW, `idevicerestore`, rollback readiness | `./debug/rollback.sh` |
| Run every check above | `./debug/all.sh` |

`debug/all.sh` runs, in order:
`state install host udev usb dfu gadget net guest processes image logs preflight rollback`.
With the iPad off, `usb`, `dfu`, `gadget`, and `guest` report missing devices. That is the expected result, not a broken script. `debug/rollback.sh` exits non-zero when the IPSW or `idevicerestore` is missing.

## Stage mapping

`pipeline/stages.tsv` is the source of truth. Its debug column:

| Stage | Main debug script |
| --- | --- |
| `00-preflight` | `debug/preflight.sh` |
| `10-dfu` | `debug/dfu.sh` |
| `20-boot` | `debug/processes.sh` |
| `30-guest-verify` | `debug/guest.sh` |
| `40-wipe` | `debug/guest.sh` |
| `50-poweroff` | `debug/processes.sh` |
| `60-dfu` | `debug/dfu.sh` |
| `70-install` | `debug/processes.sh` |
| `80-boot-installed` | `debug/processes.sh` |
| `90-verify` | `debug/guest.sh` |

`debug/install.sh` is a summary for stages 40–90. It reads the checkpoint, checks gate order, secrets, the installer lock, and rollback files. Then it prints the next command. It does not replace the stage scripts.

When a stage fails: read `./debug/state.sh`, then `./debug/logs.sh`, then the stage debug script. Retry only after you change one thing or record what you learned.

## Safety

- Do not use `debug/` to change the host. `sudo ip addr add ...` hints are instructions. Stages `30-guest-verify` and `80-boot-installed` own the real setup.
- `debug/gadget.sh` does not bind `05ac:1014` by hand. Binding by hand would hide a real engine bug.
- `debug/dfu.sh` does not trigger udev and does not unbind MFi.
- State is read with `state_decode`/`state_unquote`. It is never sourced or `eval`ed.
- Stop a run with `./pipeline/run.sh --cleanup`. Do not `kill` by hand.
