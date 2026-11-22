# ChultraView: thêm máy của cửa hàng vào VPN

Chỉ cần dán **một lệnh** trên máy cần thêm, nhập tên máy, rồi gửi **mã đăng ký** cho trung tâm.
Không cần gõ số máy hay IP: IP được tính tự động từ khóa của máy, nên không bị trùng.

## Raspberry Pi

Mở **Terminal** trên Pi, dán lệnh rồi nhấn Enter:

```bash
curl -fsSL https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/pi-install.sh | sudo bash
```

1. Script hỏi **tên máy**, ví dụ `CH Quận 1 - quầy thu ngân`. Nhấn Enter để dùng tên có sẵn.
2. Chờ khoảng 1–2 phút. Cuối cùng script in ra **mã đăng ký** bắt đầu bằng `chv1:`.
3. Gửi mã đó cho trung tâm (copy, hoặc chụp màn hình).

| Lệnh trên Pi | Tác dụng |
| --- | --- |
| `sudo chv-code` | In lại mã đăng ký |
| `sudo chv-lockdown` | Sau lần SSH đầu tiên thành công: chỉ cho trung tâm SSH/VNC vào, tắt đăng nhập SSH bằng mật khẩu |
| `sudo chv-unlock` | Gỡ khóa ở trên |

Đổi khóa (ví dụ khi nghi bị lộ):

```bash
curl -fsSL https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/pi-install.sh | sudo bash -s -- "" "" --new-key
```

## Windows

Bấm chuột phải vào nút Start, chọn **Terminal (Admin)** hoặc **Windows PowerShell (Admin)**. Dán lệnh rồi nhấn Enter:

```powershell
[Net.ServicePointManager]::SecurityProtocol='Tls12'; irm https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/win-install.ps1 | iex
```

1. Script hỏi **tên máy**. Nhấn Enter để dùng tên có sẵn.
2. Script tự cài **WireGuard** (VPN), **OpenSSH Server** (dòng lệnh) và **TightVNC** (xem và điều khiển màn hình). Bước cài OpenSSH có thể mất vài phút.
3. Cuối cùng script in ra **mã đăng ký** bắt đầu bằng `chv1win:`. Mã đã được copy sẵn vào clipboard và cũng lưu trong `C:\ProgramData\ChultraView\code.txt`.

Người đang dùng máy **không bị đăng xuất** khi trung tâm remote bằng VNC. Trung tâm thấy đúng màn hình đang hiển thị, giống UltraViewer.

Đổi khóa: chạy `$env:CHV_NEWKEY='1'` trước, rồi dán lại lệnh cài.

## Ở trung tâm

ChultraView → **Thiết bị VPN** → dán mã vào ô **Mã đăng ký** → **Đăng ký**. Khi cần remote thì bấm **Mở**, rồi **SSH** hoặc **VNC**.
Chạy lại lệnh cài đặt thì an toàn: khóa và IP giữ nguyên. Nếu đổi khóa, gửi mã mới cho trung tâm và xóa máy cũ trong ChultraView.

## An toàn

- Khóa riêng của máy **được tạo ngay trên máy** và không bao giờ rời khỏi máy.
- Các script chỉ chứa thông tin công khai: khóa công khai của trung tâm, địa chỉ trung tâm, SSH public key.
- Máy chỉ kết nối VPN được khi trung tâm bấm **Mở**, và tự đóng khi hết giờ.
- SSH và VNC **chỉ nhận kết nối từ trung tâm qua VPN**: trên Windows là ngay sau khi cài, trên Pi là sau khi chạy `sudo chv-lockdown`.

<sub>`pi-install.sh` và `win-install.ps1` được sinh từ `vpn/` của repo ChultraView (`python -m vpn.hub export`). Không sửa trực tiếp ở đây.</sub>
