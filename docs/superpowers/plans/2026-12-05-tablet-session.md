# ipad-work tablet session

1. Use the verified Arch v3 filesystem. Build into a separate copy and keep the pinned hardware partition.
2. Replace the terminal-first session with a GTK layer-shell dock and launcher. Give the dock a swipe handle and tap controls for Home and the keyboard. Keep existing touch mapping, rotation, lock and power services.
3. Install Firefox, a document reader, file manager, notes, and touch-accessible network settings from the ARM repository. Keep apps closed until requested and constrain the browser's background work.
4. Exercise the gesture thresholds and launch actions on the host. Validate the image and boot an isolated copy in QEMU at 1 GiB if the available VM kernel supports it. Leave physical device validation pending.
