# 🚀 Hướng Dẫn Deploy Nhanh Lên VPS Việt Nam

Hướng dẫn đơn giản để chạy FaceAI Server trên VPS Việt Nam.

---

## 🇻🇳 VPS Việt Nam - ViettelIDC

### Tại sao chọn ViettelIDC?
- ✅ **Hạ tầng Viettel:** Backbone mạng lớn nhất VN, cực kỳ ổn định
- ✅ **Doanh nghiệp chính thống:** Công ty con của Viettel, có hợp đồng đầy đủ
- ✅ **Hóa đơn VAT:** Hóa đơn đỏ đầy đủ cho công ty
- ✅ **SLA cam kết:** 99.9% uptime, có bồi thường nếu vi phạm
- ✅ **Support chuyên nghiệp:** Hotline 24/7, kỹ thuật viên on-site nếu cần
- ✅ **Bảo mật cao:** ISO 27001, đạt chuẩn quốc tế
- ✅ **IP sạch:** IP Việt Nam uy tín, không bị blacklist

### Gói ViettelIDC Cloud VPS (Khuyến nghị)
```
💰 Giá: ~500,000đ/tháng (có thể thương lượng theo hợp đồng dài hạn)
🖥️ CPU: 2-4 vCPU
💾 RAM: 4GB
💿 Disk: 50-100GB SSD
🌐 Bandwidth: 100Mbps - 1Gbps
📍 Data Center: HCM, HN, Đà Nẵng
🇻🇳 IP: Việt Nam (IP Viettel)
📄 Hợp đồng: Hợp đồng chính thức, hóa đọn VAT
```

**Liên hệ:**
- Website: https://viettelidc.com.vn/
- Hotline: 18008098 / 024.66.638.638
- Email: viettelidc@viettel.com.vn

### Ưu điểm ViettelIDC so với VPS giá rẻ:

| Tiêu chí | ViettelIDC | VPS Giá Rẻ (AZDIGI, etc) |
|----------|-----------|--------------------------|
| **Giá** | 500k+/tháng | 180-200k/tháng |
| **Hợp đồng** | Hợp đồng chính thức | Thỏa thuận online |
| **Hóa đơn VAT** | ✅ Đầy đủ | ⚠️ Không hoặc phải yêu cầu |
| **SLA** | 99.9% có cam kết | Không cam kết |
| **Support** | 24/7 hotline, on-site | Chat/email |
| **Uptime** | 99.9%+ | 99%+ |
| **Phù hợp** | Doanh nghiệp, sản phẩm quan trọng | Startup, cá nhân |

**→ Chọn ViettelIDC nếu:** Doanh nghiệp, cần hóa đơn VAT, cần SLA chính thức, có budget

---

## Yêu Cầu VPS

- **OS:** Ubuntu 20.04/22.04
- **RAM:** 4GB tối thiểu (8GB khuyến nghị)
- **CPU:** 2 cores tối thiểu
- **Disk:** 20GB

---

## Bước 1: Chuẩn Bị VPS (Chạy với quyền root hoặc sudo)

```bash
# Cập nhật hệ thống
apt update && apt upgrade -y

# Cài đặt Python 3.10
apt install -y python3.10 python3.10-venv python3-pip git

# Cài đặt MySQL
apt install -y mysql-server

# Cài thư viện hệ thống cho OpenCV
apt install -y libglib2.0-0 libsm6 libxext6 libxrender-dev libgomp1 libgl1-mesa-glx
```

---

## Bước 2: Cấu Hình MySQL

```bash
# Vào MySQL
mysql

# Trong MySQL console:
CREATE DATABASE TestDB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'faceai'@'localhost' IDENTIFIED BY 'your_password_here';
GRANT ALL PRIVILEGES ON TestDB.* TO 'faceai'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

⚠️ **Lưu ý:** Thay `your_password_here` bằng mật khẩu thực tế!

---

## Bước 3: Clone Code và Cài Đặt

```bash
# Tạo thư mục và clone code
cd /opt
git clone <your-repo-url> faceai
cd faceai

# Tạo virtual environment
python3.10 -m venv venv

# Kích hoạt venv
source venv/bin/activate

# Cài dependencies
pip install --upgrade pip
pip install -r requirements.txt
```

---

## Bước 4: Cấu Hình Ứng Dụng

Sửa file `config.py`:

```python
# MySQL Configuration
MYSQL_HOST = "localhost"
MYSQL_USER = "faceai"
MYSQL_PASSWORD = "your_password_here"  # Thay bằng mật khẩu thực
MYSQL_DB = "TestDB"
```

---

## Bước 5: Khởi Tạo Database

```bash
# Import schema
mysql -u faceai -p TestDB < db/schema.sql

# Hoặc chạy migration
python db/init_db.py
```

---

## Bước 6: Chạy Ứng Dụng

### Cách 1: Chạy Thủ Công (Test)

```bash
# Trong thư mục /opt/faceai
source venv/bin/activate
python main.py
```

Ứng dụng sẽ chạy tại: `http://your-vps-ip:5000`

### Cách 2: Chạy Nền Với Screen (Đơn Giản)

```bash
# Cài screen
apt install -y screen

# Tạo session
screen -S faceai

# Trong screen, chạy app
cd /opt/faceai
source venv/bin/activate
python main.py

# Thoát screen (không tắt app): Ctrl + A, rồi D

# Quay lại screen:
screen -r faceai

# Tắt app: Ctrl + C trong screen
```

### Cách 3: Chạy Với systemd (Khuyến Nghị - Tự Động Khởi Động)

Tạo file `/etc/systemd/system/faceai.service`:

```ini
[Unit]
Description=FaceAI Server
After=network.target mysql.service

[Service]
Type=simple
User=root
WorkingDirectory=/opt/faceai
ExecStart=/opt/faceai/venv/bin/python /opt/faceai/main.py
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
```

Khởi động service:

```bash
systemctl daemon-reload
systemctl enable faceai
systemctl start faceai

# Kiểm tra
systemctl status faceai

# Xem logs
journalctl -u faceai -f
```

---

## Bước 7: Mở Firewall (Nếu Cần)

```bash
# UFW
ufw allow 22      # SSH
ufw allow 5000    # FaceAI
ufw enable

# Hoặc firewalld
firewall-cmd --permanent --add-port=5000/tcp
firewall-cmd --reload
```

---

## Kiểm Tra Ứng Dụng

```bash
# Từ VPS
curl http://localhost:5000/

# Từ máy tính của bạn
curl http://your-vps-ip:5000/
```

Kết quả mong đợi:
```json
{
  "status": "ok",
  "message": "FaceAI Server is running",
  "version": "1.0",
  "api_base": "/api/v1"
}
```

---

## Backup Đơn Giản

### Backup Database

```bash
# Backup
mysqldump -u faceai -p TestDB > backup_$(date +%Y%m%d).sql

# Restore
mysql -u faceai -p TestDB < backup_20260127.sql
```

### Backup Face Database

```bash
# Backup
cp /opt/faceai/face/face_db.pkl /root/backups/face_db_$(date +%Y%m%d).pkl

# Restore
cp /root/backups/face_db_20260127.pkl /opt/faceai/face/face_db.pkl
```

### Tự Động Backup Hàng Ngày

```bash
# Tạo script backup
cat > /root/backup-faceai.sh << 'EOF'
#!/bin/bash
BACKUP_DIR="/root/backups"
mkdir -p $BACKUP_DIR
DATE=$(date +%Y%m%d)

# Backup MySQL
mysqldump -u faceai -pyour_password_here TestDB > $BACKUP_DIR/db_$DATE.sql

# Backup face_db
cp /opt/faceai/face/face_db.pkl $BACKUP_DIR/face_db_$DATE.pkl

# Xóa backup cũ hơn 7 ngày
find $BACKUP_DIR -name "*.sql" -mtime +7 -delete
find $BACKUP_DIR -name "*.pkl" -mtime +7 -delete
EOF

chmod +x /root/backup-faceai.sh

# Thêm vào cron (chạy lúc 2 giờ sáng hàng ngày)
crontab -e
# Thêm dòng:
0 2 * * * /root/backup-faceai.sh
```

---

## Quản Lý Ứng Dụng

### Nếu dùng systemd:

```bash
# Khởi động
systemctl start faceai

# Dừng
systemctl stop faceai

# Khởi động lại
systemctl restart faceai

# Xem trạng thái
systemctl status faceai

# Xem logs
journalctl -u faceai -f
```

### Nếu dùng screen:

```bash
# Vào screen
screen -r faceai

# Dừng: Ctrl + C
# Chạy lại: python main.py
# Thoát screen: Ctrl + A, D
```

---

## Troubleshooting

### App không chạy

```bash
# Kiểm tra logs
journalctl -u faceai -n 50

# Hoặc chạy trực tiếp để xem lỗi
cd /opt/faceai
source venv/bin/activate
python main.py
```

### Không kết nối được MySQL

```bash
# Kiểm tra MySQL đang chạy
systemctl status mysql

# Test kết nối
mysql -u faceai -p TestDB

# Kiểm tra mật khẩu trong config.py
```

### Port 5000 bị chiếm

```bash
# Tìm process đang dùng port 5000
lsof -i :5000

# Kill process
kill -9 <PID>
```

---

## Nâng Cấp Đơn Giản

### Cập nhật code

```bash
# Dừng app
systemctl stop faceai  # hoặc Ctrl+C trong screen

# Pull code mới
cd /opt/faceai
git pull

# Cài dependencies mới (nếu có)
source venv/bin/activate
pip install -r requirements.txt

# Chạy lại
systemctl start faceai  # hoặc python main.py trong screen
```

---

## Tổng Kết

✅ **Đã làm:**
1. Cài Python, MySQL
2. Clone code và cài dependencies
3. Cấu hình database
4. Chạy ứng dụng (systemd hoặc screen)
5. Setup backup đơn giản

⏱️ **Thời gian:** ~15-20 phút

🎯 **Kết quả:** App chạy tại `http://your-vps-ip:5000`

---

## Lưu Ý Bảo Mật Cơ Bản

- [ ] Đổi mật khẩu MySQL mặc định
- [ ] Đổi SSH port (không dùng 22)
- [ ] Cài fail2ban
- [ ] Chỉ mở port cần thiết
- [ ] Tắt root login SSH
- [ ] Backup định kỳ

---

**Nếu cần thêm:**
- SSL/HTTPS → Dùng Nginx + Let's Encrypt
- Domain → Trỏ DNS về IP VPS
- Monitoring → PM2 hoặc các tool đơn giản

**Liên hệ hỗ trợ nếu gặp vấn đề!**
