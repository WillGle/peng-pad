# Debug độc lập — chỉ đọc

Mỗi script trả lời **một** câu hỏi và chạy được bất cứ lúc nào, kể cả khi
pipeline khác đang giữ lock. Chúng không lấy `state/pipeline.lock`, không ghi
`state/` hay `logs/`, không đổi udev/driver, không bind gadget và không chạy
stage nào của pipeline.

## Chọn script theo câu hỏi

| Câu hỏi | Script |
|---|---|
| Stage map và preflight boot chỉ đọc | `./debug/preflight.sh` |
| Checkpoint, gate, host change, history | `./debug/state.sh` |
| Trạng thái install, gate, secrets, rollback, lệnh kế tiếp | `./debug/install.sh` |
| Kernel, autoprobe, MFI, NBD, process lạ | `./debug/host.sh` |
| Rule 70/71 ở `/run/udev` và `/etc/udev`, quyền node USB | `./debug/udev.sh` |
| iPad enumerate ở mode nào (`1227`, `1281`, `12ab`, `1014`)? | `./debug/usb.sh` |
| Có đúng một DFU `1227`, node ghi được, MFI bind? | `./debug/dfu.sh` |
| `1014` đã configured chưa, `bConfigurationValue`, `cdc_ncm`, IP host? | `./debug/gadget.sh` |
| Host interface/route/ping, không tự thêm IP | `./debug/net.sh` |
| Guest còn sống không, root source, block, systemd? | `./debug/guest.sh` |
| Lock, engine, Orchard/installer/restore process, tmux | `./debug/processes.sh` |
| Ảnh, kích thước, SHA mong đợi (`--hash` để băm thật) | `./debug/image.sh` |
| Log pipeline/stage/installer mới nhất | `./debug/logs.sh` |
| IPSW, `idevicerestore`, mức sẵn sàng rollback | `./debug/rollback.sh` |
| Chạy toàn bộ check trên | `./debug/all.sh` |

`debug/all.sh` chạy lần lượt:
`state install host udev usb dfu gadget net guest processes image logs preflight rollback`.
Khi iPad đang tắt, các check `usb`, `dfu`, `gadget`, `guest` sẽ báo thiếu và
`all.sh` trả về số check lỗi — đó là kết quả mong đợi, không phải hỏng script.
`debug/rollback.sh` trả nonzero nếu thiếu IPSW hoặc `idevicerestore`.

## Liên hệ với stage

`pipeline/stages.tsv` là nguồn sự thật. Cột debug tương ứng:

| Stage | Debug chính |
|---|---|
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

`debug/install.sh` là bản tổng hợp **bổ sung** cho cả chuỗi 40–90: nó đọc
checkpoint, kiểm tra thứ tự gate, secrets, installer lock và rollback, rồi in
đúng lệnh kế tiếp. Nó không thay thế script chuyên biệt của từng stage.

Khi một stage fail: đọc `./debug/state.sh`, rồi `./debug/logs.sh`, rồi script
debug của stage đó. Chỉ retry sau khi đã đổi **một** biến hoặc có một quan sát
phân biệt được giả thuyết.

## An toàn

- Không dùng `debug/` để sửa host. Các gợi ý `sudo ip addr add ...` chỉ là
  hướng dẫn; `30-guest-verify`/`80-boot-installed` mới cấu hình địa chỉ.
- `debug/gadget.sh` cố ý **không** bind `05ac:1014`; bind tay sẽ che mất việc
  engine có tạo được gadget cấu hình đúng hay không.
- `debug/dfu.sh` không trigger udev và không unbind MFI; nó chỉ đọc.
- State được đọc bằng `state_decode`/`state_unquote` trong `lib/state.sh`,
  không `source` và không `eval`.
- Dừng một run bằng `./pipeline/run.sh --cleanup`; không `kill` mù.
