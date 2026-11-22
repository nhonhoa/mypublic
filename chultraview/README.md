# ChultraView: thêm Raspberry Pi vào VPN

## Trên Pi: dán một lệnh

Mở **Terminal** trên Pi, dán lệnh dưới đây rồi nhấn Enter:

```bash
curl -fsSL https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/pi-install.sh | sudo bash
```

1. Script hỏi **tên máy**, ví dụ `CH Quận 1 - quầy thu ngân`. Nhấn Enter để dùng tên có sẵn.
2. Chờ khoảng 1–2 phút. Cuối cùng script in ra một **mã đăng ký** bắt đầu bằng `chv1:`.
3. Gửi mã đó cho trung tâm (copy, hoặc chụp màn hình).

Không cần gõ số máy hay IP: IP được tính tự động từ khóa của Pi, nên không bị trùng.

## Ở trung tâm

ChultraView → **Thiết bị VPN** → dán mã vào ô **Mã đăng ký** → **Đăng ký**. Khi cần remote thì bấm **Mở**, rồi **SSH** hoặc **VNC**.

## Lệnh hữu ích trên Pi

| Lệnh | Tác dụng |
| --- | --- |
| `sudo chv-code` | In lại mã đăng ký |
| `sudo chv-lockdown` | Sau lần SSH đầu tiên thành công: chỉ cho trung tâm SSH/VNC vào, tắt đăng nhập SSH bằng mật khẩu |
| `sudo chv-unlock` | Gỡ khóa ở trên |

Chạy lại lệnh cài đặt thì an toàn: khóa và IP giữ nguyên. Muốn đổi khóa (ví dụ khi nghi bị lộ), chạy:

```bash
curl -fsSL https://raw.githubusercontent.com/nhonhoa/mypublic/main/chultraview/pi-install.sh | sudo bash -s -- "" "" --new-key
```

Sau đó gửi mã mới cho trung tâm và xóa máy cũ trong ChultraView.

## An toàn

- Khóa riêng của Pi **được tạo ngay trên Pi** và không bao giờ rời khỏi máy.
- Script này chỉ chứa thông tin công khai: khóa công khai của trung tâm, địa chỉ trung tâm, SSH public key.
- Pi chỉ kết nối VPN được khi trung tâm bấm **Mở**, và tự đóng khi hết giờ.

<sub>`pi-install.sh` được sinh từ `vpn/pi_install.sh` của repo ChultraView (`python -m vpn.hub export`). Không sửa trực tiếp ở đây.</sub>
