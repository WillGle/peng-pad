# Debug scripts — read-only

Each script answers one question. They can run while the pipeline holds its lock. They never take the lock, write `state/` or `logs/`, change udev/drivers, or start a stage.

| Question | Script |
| --- | --- |
| Stage map and read-only boot preflight | `./debug/preflight.sh` |
| Checkpoint, gates, host changes, history | `./debug/state.sh` |
| Install readiness: gates, secrets, rollback, next command | `./debug/install.sh` |
| Kernel, autoprobe, MFi, NBD, stray processes | `./debug/host.sh` |
| Rule 70/71 and old-scheme rule line | `./debug/udev.sh` |
| Which mode is the iPad in (`1227`, `1281`, `12ab`, `1014`)? | `./debug/usb.sh` |
| One DFU `1227`, writable node, MFi bound, old-scheme quirk? | `./debug/dfu.sh` |
| Is `1014` ready: `bConfigurationValue`, `cdc_ncm`, host IP? | `./debug/gadget.sh` |
| Host link, route, ping (does not add addresses) | `./debug/net.sh` |
| Guest alive: root device, block devices, systemd | `./debug/guest.sh` |
| Lock, engine, Orchard/installer/restore processes, tmux | `./debug/processes.sh` |
| Image, size, expected SHA (`--hash` hashes it) | `./debug/image.sh` |
| Newest pipeline, stage, and installer logs | `./debug/logs.sh` |
| IPSW, `idevicerestore`, rollback readiness | `./debug/rollback.sh` |
| Run every check above | `./debug/all.sh` |

`debug/all.sh` runs: `state install host udev usb dfu gadget net guest processes image logs preflight rollback`. With the iPad off, `usb`, `dfu`, `gadget`, and `guest` report missing devices; that is expected.

## Stage mapping

`pipeline/stages.tsv` is the source of truth. Its debug column maps each stage to `debug/preflight.sh`, `debug/dfu.sh`, `debug/guest.sh`, or `debug/processes.sh`.

When a stage fails: read `./debug/state.sh`, then `./debug/logs.sh`, then the stage debug script. Retry only after changing one thing.

## Safety

- Do not use `debug/` to change the host. Printed commands are hints only.
- `debug/gadget.sh` does not bind `05ac:1014` by hand.
- `debug/dfu.sh` does not trigger udev and does not unbind MFi.
- State is read safely, never sourced or `eval`ed.
- Stop a run with `./pipeline/run.sh --cleanup`, not by `kill`.
