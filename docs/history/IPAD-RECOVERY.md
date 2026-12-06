# Khôi phục iPad Air 1 sau chuỗi DFU/checkm8

> **2026-12-05 20:05 — đường lui iPadOS đang mở:** iPadOS 12.5.8 (16H88) vẫn
> được Apple ký; `asp0n1` APFS còn nguyên; IPSW đã verify SHA-256. Xem
> [ROLLBACK-IPADOS.md](../ROLLBACK-IPADOS.md). Không chạy `orchard install` nếu
> chưa có quyết định riêng.

Ngày: 2026-12-05. Mục đích: đưa iPad về iPadOS bình thường, không mất dữ liệu,
sau khi các thử nghiệm boot Linux qua DFU bị kẹt.

## Điều quan trọng nhất

**Không có ghi nào vào bộ nhớ trong của iPad.** Toàn bộ các lần boot là:

- DFU/checkm8: exploit chạy trong RAM của bootrom, không sửa NAND.
- `orchard launch --disk`: iPad chạy kernel/rootfs từ ảnh disk **do laptop phục
  vụ qua USB/NBD**; ổ trong của iPad không bị mount/ghi.
- Không chạy `orchard install`, không flash IPSW, không DFU restore.

Vì vậy iPadOS và dữ liệu vẫn còn. Trạng thái hiện tại nhiều khả năng là:
DFU/recovery kẹt, màn hình đen, hoặc pin đã cạn sau nhiều lần reset.

## Trạng thái host hiện tại

- Không còn service/launcher Orchard nào chạy.
- Không còn tiến trình `checkra1n`/`gaster`.
- Không có thiết bị Apple nào trên USB (`lsusb -d 05ac:` rỗng).
- Không có NBD/mount nào liên quan iPad.
- Rule 71 (unbind MFI) đã bị xoá; không còn auto-exploit.

## Các bước khôi phục (làm đúng thứ tự)

### 1. Sạc trước, đừng vội bấm nút

1. Rút cáp khỏi laptop.
2. Cắm iPad vào **củ sạc tường** (12W trở lên), cáp trực tiếp, không qua hub.
3. Sạc **30–60 phút**. DFU/black screen rất hao pin; pin cạn thì iPad không
   enumerate USB và không lên màn hình.

### 2. Thoát DFU/recovery bằng force restart

Sau khi sạc:

1. Giữ đồng thời **Power + Home**.
2. Giữ **10–15 giây**, đến khi màn hình hiện **logo Apple** thì thả cả hai.
3. Nếu không thấy logo, thử lại một lần, giữ đến **20 giây**.

- Nếu hiện logo Apple → iPadOS đang boot → chờ lên màn hình khoá.
- Nếu hiện màn hình **cáp + biểu tượng laptop (Recovery Mode)** → làm lại bước
  force restart. Nếu vẫn vào Recovery, xem mục 4.

### 3. Nếu lên iPadOS

- Kiểm tra pin, sạc tiếp cho >30%.
- Dữ liệu/app vẫn nguyên.
- Không cần restore.

### 4. Nếu kẹt Recovery Mode

1. Kết nối iPad với Mac/PC có Finder/iTunes.
2. Chọn **Update** trước (giữ dữ liệu, cài lại iOS).
3. Chỉ chọn **Restore** nếu Update thất bại — Restore sẽ **xoá toàn bộ dữ liệu**.

Không chọn Restore chỉ vì máy đang ở Recovery; force restart thường đủ.

### 5. Nếu laptop không thấy iPad sau khi sạc

- Thử cáp khác và cổng USB trực tiếp (không hub), chỉ để khôi phục.
- Thử máy tính khác nếu có.
- Nếu vẫn không thấy và không lên logo: để sạc lâu hơn (2–3 giờ) rồi lặp lại
  force restart.

## Không làm nữa

- Không chạy lại `orchard-stable.sh launch`, `checkra1n`, `gaster`, hay bất kỳ
  lệnh DFU/checkm8 nào cho đến khi iPad đã về iPadOS và bạn chủ động muốn thử.
- Không DFU restore khi chưa thử force restart + Update.
- Không cắm qua hub/dock trong lúc khôi phục.

## Khi nào coi là đã cứu được

- iPad lên màn hình khoá iPadOS, hoặc
- Finder/iTunes nhận iPad ở chế độ bình thường và Update thành công.

Sau đó mới bàn lại chuyện Linux, với một quy trình ít rủi ro hơn: kiểm tra pin,
một lần DFU duy nhất, log rõ ràng, và dừng ngay khi USB không ổn định.
