# Rollback iPadOS — giữ một đường lui

Cập nhật: 2026-12-05 20:05 +07.

Mục tiêu: giữ một đường lui **bên ngoài** — IPSW + `idevicerestore` — ngay cả
khi iPadOS trên máy bị xoá để cài Linux. **Không bắt buộc giữ bản iPadOS đang
cài**; thứ cần giữ là IPSW, checksum, công cụ restore và trạng thái ký của
Apple. Tài liệu này không thực hiện cài Linux; nó ghi lại đường lui.

## 1. Trạng thái hiện tại

| Mục | Giá trị |
|---|---|
| iPadOS | **12.5.8 (16H88)**, bản cuối cho iPad4,1 |
| Internal storage | `/dev/asp0n1p1`, **APFS**, 14.9 GB, label trống |
| Mount | **Không mount** trong Linux hiện tại |
| Linux đang chạy | `peng-pad` host-backed NBD (`/dev/nbd0p2`) |
| Ghi vào internal | **Không** — boot hiện tại chỉ đọc/ghi image trên laptop |
| Apple signing | **signed=True** cho 12.5.8/16H88 (kiểm tra 2026-12-05 20:03) |
| IPSW | `firmware/iPad_64bit_12.5.8_16H88_Restore.ipsw` |
| IPSW size | 2,963,007,018 bytes |
| IPSW SHA-256 | `8d0c6a232e720246d8b699bfe2240833560221e8a4bf10fcb707b73be412b5f3` |
| IPSW backup | `iPad_64bit_12.5.8_16H88_Restore.ipsw` (cùng SHA-256) |
| Tool | `idevicerestore 1.0.0-unstable-2026-07-26` qua `nix-shell` |
| Script | `scripts/idevicerestore-reset.sh` |
| Restore đã kiểm chứng | `logs/idevicerestore-20261205-172216.log` (17:22 → 17:27, `DONE`) |

Sau restore 17:27, iPad đã lên lại Hello/setup và `ideviceinfo` trả về
`iPad4,1` / `12.5.8` / serial `DLXLQ3CAF4YH`. Đây là iPadOS sạch, không có dữ
liệu người dùng; người dùng đã nói không cần dữ liệu iPadOS.

**Quyết định 2026-12-05:** người dùng không cần giữ bản iPadOS đang cài; có
thể xoá `asp0n1` để cài Linux. Đường lui được chuyển sang IPSW + signing +
`idevicerestore`, không phụ thuộc bản đang cài.

## 2. Quy tắc giữ đường lui

1. **Trước khi xoá/cài**, kiểm tra Apple còn ký 12.5.8 và IPSW SHA-256 khớp.
   Chỉ proceed khi `signed=True`; nếu `False`, dừng lại.
2. Giữ IPSW ở cả hai bản; kiểm tra SHA trước mỗi lần restore.
3. Giữ `scripts/idevicerestore-reset.sh` và `docs/ROLLBACK-IPADOS.md`; script
   không phụ thuộc iPadOS đang cài, chỉ cần DFU/Recovery.
4. Không cần giữ `asp0n1`; khi cài Linux, nó sẽ bị xoá/partition lại. Nếu chưa
   cài Linux, có thể giữ iPadOS như tiện lợi, nhưng không coi đó là đường lui
   bắt buộc.
5. Sau khi cài Linux internal, vẫn giữ IPSW + script cho đến khi hệ mới boot ổn
   định; nếu hệ mới hỏng, restore iPadOS từ DFU.

## 3. Quy trình rollback

> Đây là đường lui sau khi đã xoá iPadOS. Trước khi xoá, xem quy trình cài an
> toàn tại [INSTALL-INTERNAL-SAFE.md](INSTALL-INTERNAL-SAFE.md) và chạy
> `scripts/preflight-install.sh`.

Điều kiện: iPad đang ở **DFU `05ac:1227`** hoặc **Recovery `05ac:1281`**;
Linux/Orchard đã dừng; iPad không còn ở `05ac:1014`.

```sh
cd /mnt/vault/dev/hardware-lab/ipad-jb
./scripts/idevicerestore-reset.sh
```

Script sẽ:

1. Kiểm tra IPSW tồn tại và SHA-256 khớp hash ở trên.
2. Chờ iPad ở Recovery/DFU (tối đa `WAIT`, mặc định 600 s).
3. Start `usbmuxd` nếu chưa chạy (cần cho ASR port 12345).
4. Unbind `apple_mfi_fastcharge`, `modprobe -r`, tạm đặt
   `/sys/bus/usb/drivers_autoprobe=0` (khôi phục khi exit).
5. Chạy `idevicerestore -e -y -R` (Recovery) hoặc không `-R` (DFU), kèm
   `--logfile=logs/idevicerestore-<timestamp>.log`.
6. Hỏi gõ `ERASE` trước khi xoá; có thể đặt `ASSUME_YES=1` để bỏ prompt.

Kỳ vọng trong log:

```text
IPSW Product Version: 12.5.8
IPSW Product Build: 16H88
This restore will erase all device data.
...
Status: Restore Finished
DONE
```

Sau đó iPad tự khởi động vào Hello/setup. Kiểm tra:

```sh
ideviceinfo 2>/dev/null | grep -E 'ProductType|ProductVersion|ProductBuildVersion|SerialNumber'
# ProductType: iPad4,1
# ProductVersion: 12.5.8
# ProductBuildVersion: 16H88
```

## 4. Giới hạn của đường lui

- **Apple có thể ngừng ký 12.5.8 bất cứ lúc nào.** Hiện tại (2026-12-05)
  `ipsw.me` báo `signed=True`; nếu chuyển sang `False`, restore thường sẽ
  không lấy được SHSH và `idevicerestore` sẽ fail ở bước TSS.
- Chưa lưu SHSH blob. Với A7/SEP, restore bằng blob đã lưu + futurerestore
  chưa được xác minh trên máy này; đừng coi đó là đường lui đã có.
- Đường lui hiện tại là **IPSW + `idevicerestore` + Apple signing**; không phụ
  thuộc việc `asp0n1` còn iPadOS hay không. Giữ iPadOS trên máy chỉ là tiện
  lợi (boot nhanh, không cần restore), không phải điều kiện của đường lui.
- Restore bằng `idevicerestore` **xoá toàn bộ dữ liệu** trên iPad.
- Không dùng hub/dock khi restore; cắm trực tiếp, ưu tiên Recovery 1281 vì
  enumerate ổn định hơn DFU sau checkm8.

## 5. Kiểm tra định kỳ

```sh
# 1. Signing
curl -sS 'https://api.ipsw.me/v4/device/iPad4,1?type=ipsw' \
  | python3 -c 'import sys,json; d=json.load(sys.stdin); [print(f["version"],f["buildid"],f["signed"]) for f in d["firmwares"] if f["version"]=="12.5.8"]'

# 2. IPSW integrity
cd firmware && sha256sum -c SHA256SUMS.ipsw

# 3. Internal iPadOS còn nguyên (từ Linux đang chạy)
ssh tablet@172.16.42.1 'lsblk -f /dev/asp0n1; findmnt -rn -S /dev/asp0n1p1 || true'
```

## 6. Bằng chứng

- `logs/idevicerestore-20261205-172216.log` — restore thành công, `DONE`.
- `logs/ipsw-verify-20261205-200500.log` — SHA-256 cả hai bản IPSW.
- `logs/ipsw-signing-20261205-200500.json` — Apple signing tại 20:03.
- `logs/rollback-state-20261205-200500.log` — `asp0n1` APFS, không mount.
- `firmware/SHA256SUMS.ipsw` — checksum để kiểm tra lại.
- `scripts/idevicerestore-reset.sh` — script restore đã dùng.
- `docs/IPAD-RECOVERY.md` — hướng dẫn khôi phục/force restart.
