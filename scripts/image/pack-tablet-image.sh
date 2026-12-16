#!/usr/bin/env bash
# Reassemble the tablet disk offline from an ext4 root and a verified GPT template.
set -euo pipefail
if (( $# != 3 )); then
    echo "Usage: $0 ROOT_EXT4 GPT_TEMPLATE OUTPUT_IMAGE" >&2
    exit 2
fi

root=$1
template=$2
output=$3
sector_size=4096
root_start=262400
root_sectors=7549952
root_end=$((root_start + root_sectors))
disk_bytes=32000000000
[[ $(stat -c %s "$root") == "$((root_sectors * sector_size))" ]]
[[ $(stat -c %s "$template") == "$disk_bytes" ]]
sfdisk --sector-size "$sector_size" --verify "$template"
sfdisk --sector-size "$sector_size" --json "$template" | python3 -c '
import json, sys
table = json.load(sys.stdin)["partitiontable"]
partitions = [(p["start"], p["size"], p["uuid"].lower()) for p in table["partitions"]]
if table["label"] != "gpt" or partitions != [
    (256, 262144, "25f55ee9-7510-47c9-99f5-793517d876d1"),
    (262400, 7549952, "e0ce46c1-f228-4e4f-9274-4f3b6117ab6f"),
]:
    sys.exit("Unexpected tablet partition layout or identifiers")
'
boot=$(dd if="$template" bs=1M skip=1 count=1024 status=none | sha256sum)
if [[ ${boot%% *} != 0684c8506e8d66f969b16a9de0fe7cd9096b34641e8ceb4a6527a174700ab94a ]]; then
    echo "Boot partition checksum mismatch" >&2
    exit 1
fi
e2fsck -fn "$root"

scratch=$(mktemp -- "${output}.partial.XXXXXX")
trap 'unlink -- "$scratch"' EXIT
dd if="$template" of="$scratch" bs=1M count=1025 conv=sparse status=none
dd if="$root" of="$scratch" bs=1M seek=1025 conv=sparse,notrunc status=none
dd if="$template" of="$scratch" bs="$sector_size" skip="$root_end" seek="$root_end" conv=notrunc status=none
sfdisk --sector-size "$sector_size" --verify "$scratch"
cmp -i 1048576 -n 1073741824 "$scratch" "$template"
cmp -i "$((root_start * sector_size)):0" -n "$((root_sectors * sector_size))" "$scratch" "$root"
ln -T -- "$scratch" "$output"
