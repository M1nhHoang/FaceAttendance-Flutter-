# HƯỚNG DẪN SỬ DỤNG ỨNG DỤNG CHẤM CÔNG KHUÔN MẶT
# FACE ATTENDANCE APP - USER GUIDE

---

## Mục lục

1. [Giới thiệu](#1-giới-thiệu)
2. [Cài đặt ứng dụng](#2-cài-đặt-ứng-dụng)
3. [Đăng nhập](#3-đăng-nhập-lần-đầu)
4. [Các vai trò người dùng](#4-các-vai-trò-người-dùng)
5. [Hướng dẫn cho Nhân viên](#5-hướng-dẫn-cho-nhân-viên)
6. [Hướng dẫn cho Station](#6-hướng-dẫn-cho-station)
7. [Hướng dẫn cho Admin](#7-hướng-dẫn-cho-admin)
8. [Câu hỏi thường gặp](#8-câu-hỏi-thường-gặp)
9. [Xử lý sự cố](#9-xử-lý-sự-cố)
10. [Liên hệ hỗ trợ](#10-liên-hệ-hỗ-trợ)

---

## 1. Giới thiệu

### 1.1 Face Attendance là gì?

Face Attendance là ứng dụng chấm công thông minh sử dụng công nghệ **nhận diện khuôn mặt AI** để ghi nhận giờ vào/ra của nhân viên một cách:
- ⚡ **Nhanh chóng** - Chỉ mất 1-2 giây
- 🎯 **Chính xác** - Độ chính xác > 95%
- 🔒 **An toàn** - Không thể gian lận
- 📱 **Tiện lợi** - Chấm công mọi lúc, mọi nơi

### 1.2 Tính năng chính

#### Dành cho Nhân viên:
- ✅ Check-in/Check-out bằng khuôn mặt
- ✅ Xem lịch sử chấm công cá nhân
- ✅ Xem lịch sử vi phạm và quota
- ✅ Nhận thông báo nhắc nhở

#### Dành cho Station (Trạm chấm công):
- ✅ Nhận diện khuôn mặt cho tất cả nhân viên
- ✅ Xem logs chấm công real-time
- ✅ Không cần đăng nhập

#### Dành cho Admin:
- ✅ Check-in/Check-out bằng khuôn mặt
- ✅ Quản lý danh sách nhân viên
- ✅ Xem tất cả logs chấm công
- ✅ Theo dõi vi phạm toàn công ty
- ✅ Cấu hình quy tắc chấm công
- ✅ Xuất báo cáo

### 1.3 Yêu cầu hệ thống

**Android:**
- Hệ điều hành: Android 5.0 trở lên
- Camera: Ít nhất 5MP (khuyến nghị 8MP+)
- RAM: Tối thiểu 2GB
- Kết nối: Internet (WiFi hoặc 4G)
- GPS: Bắt buộc (để ghi nhận vị trí)

**iOS:**
- Hệ điều hành: iOS 12.0 trở lên
- Camera: Camera trước
- Kết nối: Internet
- Location Services: Bắt buộc

---

## 2. Cài đặt ứng dụng

### 2.1 Tải ứng dụng

**Android:**
1. Mở **Google Play Store**
2. Tìm kiếm "**Face Attendance**"
3. Nhấn **Cài đặt**
4. Chờ tải về hoàn tất

**iOS:**
1. Mở **App Store**
2. Tìm kiếm "**Face Attendance**"
3. Nhấn **Tải về**
4. Nhập mật khẩu Apple ID nếu được yêu cầu

### 2.2 Cấp quyền cho ứng dụng

Khi mở ứng dụng lần đầu, bạn cần cấp các quyền sau:

#### 📷 **Camera**
- **Mục đích:** Chụp ảnh khuôn mặt để nhận diện
- **Hành động:** Nhấn **Cho phép** khi được hỏi

#### 📍 **Vị trí (Location)**
- **Mục đích:** Ghi nhận vị trí check-in/check-out
- **Hành động:** Chọn **Cho phép mọi lúc** hoặc **Cho phép khi sử dụng**

#### 🔔 **Thông báo (Notifications)**
- **Mục đích:** Nhận nhắc nhở và cảnh báo vi phạm
- **Hành động:** Nhấn **Cho phép**

> ⚠️ **Lưu ý:** Nếu không cấp quyền, ứng dụng sẽ không hoạt động đúng.

### 2.3 Kiểm tra cài đặt

Sau khi cài đặt, hãy kiểm tra:
- [ ] Kết nối Internet (WiFi hoặc 4G)
- [ ] GPS đã bật
- [ ] Camera hoạt động bình thường
- [ ] Đủ dung lượng lưu trữ (ít nhất 100MB)

### 2.4 Cấu hình Server lần đầu 🆕

**Quan trọng:** Trước khi đăng nhập, bạn cần cấu hình địa chỉ server mà app sẽ kết nối tới.

#### 2.4.1 Khi nào cấu hình Server?

**Lần đầu mở app:**
- Màn hình "Cấu hình Server" sẽ tự động hiện ra
- Bạn bắt buộc phải nhập thông tin server trước khi đăng nhập

**Thay đổi server sau này:**
- Vào màn hình Đăng nhập
- Nhấn nút "Server Configuration" ở phía dưới
- Nhập thông tin server mới

#### 2.4.2 Lấy thông tin Server

Liên hệ **IT Admin/Quản trị viên** của công ty để lấy:

**Cách 1: Dùng IP (mạng local):**
```
Địa chỉ IP: 192.168.1.100
Port: 8000
```

**Cách 2: Dùng Domain (Internet/Cloud):**
```
Domain: face.company.com
Port: 5000
```

hoặc (nếu dùng port mặc định):
```
Domain: https://face.company.com
Port: 443
```

#### 2.4.3 Nhập cấu hình Server

> ℹ️ **Quan trọng:** Màn hình này **KHÔNG cần server đang chạy**. Bạn chỉ cần nhập thông tin và lưu. Server chỉ cần khi đăng nhập.

**App hỗ trợ 2 cách cấu hình:**

### 📌 **Cách 1: IP + Port** (Dành cho server local hoặc IP public)

1. Mở app, màn hình **"Cấu hình Server"** sẽ hiện ra
2. Chọn tab **"IP + Port"**
3. **Nhập địa chỉ IP Server:**
   - Ví dụ: `192.168.1.100`, `171.244.41.218`
   - Dùng cho server local (mạng nội bộ) hoặc IP public
4. **Nhập Port:**
   - Ví dụ: `8000`, `5000`, `80`, `443`
   - Phải là số từ 1-65535
5. **Nhấn "Kiểm tra kết nối"** (TÙY CHỌN)
   - Chỉ dùng để xác nhận server có đang chạy không
   - ✅ Nếu thành công: Hiển thị "Kết nối thành công! ✓"
   - ❌ Nếu thất bại: Vẫn có thể lưu và thử login sau
   - **Lưu ý:** Nếu server chưa chạy, bỏ qua bước này và nhấn "Lưu" trực tiếp
6. **Nhấn "Lưu và Tiếp tục"**
   - Cấu hình được lưu vào thiết bị (offline, không cần server)
   - Chuyển sang màn hình Đăng nhập

---

### 📌 **Cách 2: Domain** (Dành cho server cloud với domain)

1. Mở app, màn hình **"Cấu hình Server"** sẽ hiện ra
2. Chọn tab **"Domain"**
3. **Nhập địa chỉ Domain đầy đủ:**
   - Bao gồm `http://` hoặc `https://` và port nếu cần
   - **Ví dụ:**
     - `http://face.company.com` → Tự động dùng port 80
     - `https://face.company.com` → Tự động dùng port 443
     - `http://api.example.com:5000` → Port tùy chỉnh 5000
     - `https://app.azvision.ai:8000` → HTTPS với port 8000
4. **Nhấn "Kiểm tra kết nối"** (TÙY CHỌN)
   - Xác nhận server có đang chạy không
5. **Nhấn "Lưu và Tiếp tục"**
   - App tự động parse domain ra IP và Port để lưu
   - Chuyển sang màn hình Đăng nhập

---

#### 2.4.4 Lưu ý quan trọng

> ✅ **CẤU HÌNH không cần server:**
> - Nhập IP/Port và lưu hoạt động hoàn toàn offline
> - Dữ liệu lưu vào thiết bị local (SharedPreferences)
> - Có thể cấu hình trước khi server sẵn sàng

> ⚠️ **LOGIN và các chức năng sau mới cần server:**
> - Server phải chạy phần mềm Face Attendance Backend
> - Endpoint `/api/v1/login` phải hoạt động
> - Nếu server chưa chạy, bạn sẽ không đăng nhập được

> 💡 **Mẹo:**
> - **Có thể cấu hình trước:** Nhập IP/Port ngay cả khi server chưa sẵn sàng
> - **Test connection:** Chỉ để kiểm tra, không bắt buộc
> - **Thay đổi sau:** Có thể vào lại "Server Configuration" từ màn hình Login bất kỳ lúc nào

#### 2.4.5 Ví dụ cấu hình

### **Mode 1: IP + Port** 

**Ví dụ 1A: Server Local Network**
```
Tab: IP + Port
Địa chỉ IP Server: 192.168.1.100
Port: 8000
```
→ Kết nối tới: `http://192.168.1.100:8000`

**Ví dụ 1B: Server IP Public**
```
Tab: IP + Port
Địa chỉ IP Server: 171.244.41.218
Port: 5000
```
→ Kết nối tới: `http://171.244.41.218:5000`

---

### **Mode 2: Domain**

**Ví dụ 2A: Domain HTTP (Port 80 - mặc định)**
```
Tab: Domain
Địa chỉ Domain: http://face.company.com
```
→ Kết nối tới: `http://face.company.com` (port 80)

**Ví dụ 2B: Domain HTTPS (Port 443 - mặc định)**
```
Tab: Domain
Địa chỉ Domain: https://face.company.com
```
→ Kết nối tới: `https://face.company.com` (port 443)

**Ví dụ 2C: Domain với Port tùy chỉnh**
```
Tab: Domain
Địa chỉ Domain: http://app.azvision.ai:5000
```
→ Kết nối tới: `http://app.azvision.ai:5000`

**Ví dụ 2D: Domain HTTPS với Port tùy chỉnh**
```
Tab: Domain
Địa chỉ Domain: https://api.example.com:8443
```
→ Kết nối tới: `https://api.example.com:8443`

---

> 💡 **Khi nào dùng mode nào?**
> - **IP + Port**: Dùng khi có IP (local hoặc public) và biết rõ port
> - **Domain**: Dùng khi có domain/subdomain, đặc biệt với HTTPS
> 
> **Mẹo chọn:**
> - Server local trong công ty → Dùng **IP + Port**
> - Server cloud có domain → Dùng **Domain**
> - Không chắc → Hỏi IT Admin

---

## 3. Đăng nhập

> 📋 **Điều kiện:** Bạn đã hoàn tất [2.4 Cấu hình Server](#24-cấu-hình-server-lần-đầu-)

### 3.1 Nhận thông tin đăng nhập

Thông tin đăng nhập sẽ được **HR/Admin** cấp cho bạn qua email hoặc giấy:

```
Tên đăng nhập: john_doe
Mật khẩu tạm: 123
```

### 3.2 Đăng nhập

1. Mở ứng dụng **Face Attendance**
2. Nhập **Tên đăng nhập** (login_name)
3. Nhập **Mật khẩu**
4. Nhấn nút **ĐĂNG NHẬP**

### 3.3 Đổi mật khẩu lần đầu

Sau khi đăng nhập lần đầu, **bắt buộc** phải đổi mật khẩu:

1. Vào **Đổi mật khẩu**
2. Nhập **Mật khẩu hiện tại**: `123`
3. Nhập **Mật khẩu mới**
4. Nhập lại **Xác nhận mật khẩu mới**
5. Nhấn **LƯU**

> 💡 **Mẹo:** Chọn mật khẩu dễ nhớ nhưng khó đoán, tránh sử dụng 123456, password, v.v.

### 3.4 Đăng ký khuôn mặt lần đầu

**Lưu ý quan trọng:** Khuôn mặt của bạn đã được **Admin/HR đăng ký sẵn** khi tạo tài khoản.

**Quy trình đăng ký do Admin thực hiện:**
1. Admin tạo tài khoản cho bạn trong hệ thống
2. Admin nhấn **Chụp ảnh khuôn mặt**
3. Admin đưa điện thoại/tablet cho bạn
4. Bạn **hướng khuôn mặt vào camera**
5. Hệ thống tự động chụp và lưu khuôn mặt của bạn
6. Admin hoàn tất đăng ký

**Sau đó, bạn nhận được:**
- Thông tin đăng nhập (tên đăng nhập + mật khẩu tạm)
- Có thể đăng nhập và sử dụng ngay

**Lưu ý khi chụp ảnh khuôn mặt:**
- ✅ Ánh sáng đủ (không quá tối hoặc chói)
- ✅ Khuôn mặt nhìn thẳng vào camera
- ❌ Không nghiêng đầu quá 15 độ
- ❌ Không có nhiều người trong khung hình

---

## 4. Các vai trò người dùng

Ứng dụng hỗ trợ **3 vai trò** với quyền hạn khác nhau:

### 4.1 User/Employee (Nhân viên)

**Chức năng:**
- Check-in/Check-out cá nhân
- Xem logs chấm công của mình
- Xem vi phạm và quota

### 4.2 Station (Trạm chấm công)

**Mục đích:** Đặt tại cổng công ty để nhân viên check-in/check-out hàng loạt

**Chức năng:**
- Nhận diện khuôn mặt cho TẤT CẢ nhân viên
- Xem logs check-in/check-out real-time
- Không cần đăng nhập

**Cách sử dụng:**
1. Chọn vai trò **Station** khi mở app
2. Tablet/điện thoại sẽ ở chế độ nhận diện liên tục
3. Nhân viên chỉ cần đứng trước camera
4. Hệ thống tự động nhận diện và check-in/check-out

### 4.3 Admin (Quản trị viên)

**Chức năng:**
- Check-in/Check-out cá nhân
- Quản lý danh sách nhân viên
- Thêm/Sửa/Xóa nhân viên
- Xem tất cả logs chấm công
- Theo dõi vi phạm toàn công ty
- Cấu hình quy tắc chấm công
- Xuất báo cáo

---

## 5. Hướng dẫn cho Nhân viên

### 5.1 Check-in (Chấm công vào)

**Bước 1:** Vào **Timekeeping* > **Check-in / Check-out**

**Bước 2:** Camera sẽ tự động mở

**Bước 3:** Hướng khuôn mặt vào camera
- Giữ khoảng cách 30-50cm
- Nhìn thẳng vào camera
- Ánh sáng đủ sáng

**Bước 4:** Ứng dụng sẽ:
- Phát hiện khuôn mặt (khung hình đỏ xuất hiện)
- Tự động chụp ảnh
- Nhận diện khuôn mặt
- Lấy vị trí GPS

**Bước 5:** Chờ kết quả (2-3 giây)

**Kết quả:**

✅ **Thành công:**
```
✅ John Doe
Độ chính xác: 95%
Thời gian: 08:05
Vị trí: Công ty ABC, TP.HCM
```

🔊 **Phản hồi bằng giọng nói:**
```
"Chào John Doe"
```


### 5.2 Check-out (Chấm công ra)

**Quy trình tương tự Check-in:**

1. Vào **Timekeeping** > **Check-in / Check-out**
2. Hướng khuôn mặt vào camera
3. Hệ thống tự động nhận diện
4. Hiển thị kết quả check-out

**Kết quả:**

✅ **Thành công:**
```
✅ John Doe
Độ chính xác: 95%
Thời gian: 17:30
Vị trí: Công ty ABC, TP.HCM
```
🔊 **Phản hồi bằng giọng nói:**
```
"Chào John Doe"
```


### 5.3 Xem lịch sử chấm công

**Bước 1:** Vào **History**:
- **Check-in**: Xem logs check-in
- **Check-out**: Xem logs check-out
- **All**: Xem logs check-in

**Bước 2:** Chọn thời gian:
- **Ngày**
- **Tháng**

**Bước 3:** Xem danh sách logs

**Thông tin hiển thị:**
```
┌─────────────────────────────────────┐
│  📅 22/01/2026                      │
├─────────────────────────────────────┤
│  Check-in                           │
│  In: 8:05                           │
│  Out: X                             │
│  Vị trí: Công ty ABC                │
│  Độ chính xác: 96.5%                │
├─────────────────────────────────────┤
│  Check-out                          │
│  In: 8:05                           │
│  Out: 17:15                         │
│  Vị trí: Công ty ABC                │
│  Độ chính xác: 96.5%                │
│  Tổng giờ làm: 8h 25m               │
└─────────────────────────────────────┘
```

### 5.4 Xem logs vi phạm

**Bước 1:** Vào **History* > **Violations**

**Bước 2:** Chọn thời gian:
- **Ngày**
- **Tháng**

**Bước 3:** Xem danh sách logs:
- **Đi trễ**: Vi phạm đi trễ
- **Về sớm**: Vi phạm về sớm
- **Auto checkout**: Vi phạm quên Check-out

**Hiển thị:**
```
┌─────────────────────────────────────┐
│  Đi trễ                             │
├─────────────────────────────────────┤
│  ❌ Vi phạm                         │
│  Bạn đã checkin lúc 8:10 (trễ 10p)  │
│  Lần này tính vi phạm giờ làm việc  │
├─────────────────────────────────────┤
│  ⚠️ Dùng quota                      │
│  Bạn đã checkin lúc 8:05 (trễ 5p)   │
│  Bạn còn 2/3 lần đi trễ hợp lệ      │
└─────────────────────────────────────┘

┌─────────────────────────────────────┐
│  Về sớm                             │
├─────────────────────────────────────┤
│  ❌ Vi phạm                         │
│  Bạn đã checkout lúc 16:50 (sớm 10p)│
│  Lần này tính vi phạm giờ làm việc  │
├─────────────────────────────────────┤
│  ⚠️ Dùng quota                      │
│  Bạn đã checkout lúc 16:05 (sớm 5p) │
│  Bạn còn 2/3 lần về sớm hợp lệ      │
└─────────────────────────────────────┘

┌─────────────────────────────────────┐
│  Auto checkout                      │
├─────────────────────────────────────┤
│  Tự động checkout                   │
└─────────────────────────────────────┘
```

### 5.5 Nhận thông báo

Ứng dụng sẽ gửi thông báo trong các trường hợp:

**🔔 Nhắc nhở Checkin:**
```
⏰ Nhắc nhở
Xin chào
Sắp đến giờ checkin hôm nay. Vui lòng checkin!
(Gửi lúc 7:55 - trước giờ làm việc 5 phút)
```

**🔔 Nhắc nhở Checkout:**
```
⏰ Nhắc nhở
Xin chào
Đã đến giờ checkout hôm nay. Vui lòng checkout!
(Gửi lúc 17:30 - giờ tan làm)
```

**Cài đặt thông báo:**
1. Vào **Cài đặt điện thoại**
2. Chọn **Ứng dụng** > **Face Attendance**
3. Bật **Thông báo**
4. Chọn **Âm thanh** và **Ưu tiên**

---

## 6. Hướng dẫn cho Station

### 6.1 Thiết lập Station

**Thiết bị phù hợp:**
- Tablet Android (khuyến nghị 10 inch trở lên)
- Hoặc điện thoại Android (tối thiểu 6 inch)
- Camera trước chất lượng tốt (8MP+)
- Kết nối WiFi ổn định

**Vị trí đặt:**
- Cổng vào công ty
- Nơi có ánh sáng đủ sáng (tránh ngược sáng)
- Chiều cao: 1.5m - 1.7m (ngang tầm mắt người đứng)
- Khoảng cách nhân viên đứng: 50cm - 100cm

### 6.2 Chế độ Station

**Khởi động:**
1. Mở ứng dụng **Face Attendance**
2. Đăng nhập với username = **Station** và password = **station123**
3. Camera tự động bật

**Giao diện:**
```
┌─────────────────────────────────────┐
│                                     │
│         [CAMERA PREVIEW]            │
│                                     │
│    Đưa khuôn mặt vào khung hình     │
│                                     │
├─────────────────────────────────────┤
│  ✅ John Doe                        │
│  Độ chính xác: 92%                  │
│  Check-in 08:03                     │
│  Vị trí: Công ty ABC, TP.HCM        │
└─────────────────────────────────────┘
```

### 6.3 Quy trình chấm công Station

**Nhân viên:**
1. Đứng trước camera (50-100cm)
2. Nhìn thẳng vào camera
3. Giữ yên 1-2 giây

**Hệ thống:**
1. Tự động phát hiện khuôn mặt
2. Nhận diện người
3. Check-in hoặc Check-out tự động
4. Hiển thị kết quả + phát âm thanh

**Kết quả:**

✅ **Thành công:**
```
┌─────────────────────────────────────┐
│  ✅ CHECK-IN THÀNH CÔNG             │
│                                     │
│  👤 Nguyễn Văn A                    │
│  🕐 08:05                           │
│  📍 Công ty ABC                     │
│                                     │
└─────────────────────────────────────┘

🔊 "Xin chào, Nguyễn Văn A"
```

### 6.4 Xử lý sự cố Station

**Vấn đề:** Camera không bật
- ✅ Kiểm tra quyền Camera
- ✅ Khởi động lại ứng dụng
- ✅ Khởi động lại thiết bị

**Vấn đề:** Không nhận diện được ai
- ✅ Kiểm tra ánh sáng (quá tối/chói?)
- ✅ Lau camera
- ✅ Kiểm tra kết nối Internet
- ✅ Kiểm tra server backend

**Vấn đề:** Nhận diện chậm
- ✅ Kiểm tra kết nối WiFi
- ✅ Khởi động lại ứng dụng
- ✅ Xóa cache ứng dụng

---

## 7. Hướng dẫn cho Admin

### 7.1 Quản lý nhân viên

#### 7.1.1 Xem danh sách nhân viên

**Bước 1:** Vào **HR** 

**Bước 2:** Xem danh sách tất cả nhân viên

**Thông tin hiển thị:**
```
┌─────────────────────────────────────┐
│  🔍 [Tìm kiếm...]                   │
├─────────────────────────────────────┤
│  👤 Nguyễn Văn A                    │
│  📧 nguyenvana@company.com          │
│  🏢 Phòng IT                        │
│  ────────────────────────────       │
│  👤 Trần Thị B                      │
│  📧 tranthib@company.com            │
│  🏢 Phòng HR                        │
└─────────────────────────────────────┘
```

**Chức năng:**
- 🔍 **Tìm kiếm:** Theo tên
- 🔍 **List:** Theo phòng ban
- ➕ **Thêm nhân viên mới**
- ✏️ **Chỉnh sửa:** Nhấn vào nhân viên
- 🗑️ **Xóa:** Vuốt sang trái

#### 7.1.2 Thêm nhân viên mới

**Bước 1:** Nhấn nút **➕ Thêm nhân viên**

**Bước 2:** Điền thông tin:

```
┌─────────────────────────────────────┐
│  THÊM NHÂN VIÊN MỚI                 │
├─────────────────────────────────────┤
│  Tên đăng nhập *                    │
│  [john_doe]                         │
│                                     │
│  Họ tên đầy đủ *                    │
│  [Nguyễn Văn A]                     │
│                                     │
│  Mã nhân viên *                     │
│  [EMP001]                           │
│                                     │
│  Email *                            │
│  [nguyenvana@company.com]           │
│                                     │
│  Số điện thoại                      │
│  [0901234567]                       │
│                                     │
│  Phòng ban *                        │
│  [▼ IT]                             │
│                                     │
│  Chức vụ                            │
│  [▼ Developer]                      │
│                                     │                    
│                                     │
│  [Chụp ảnh khuôn mặt]               │
│                                     │
│  [LƯU]  [HỦY]                       │
└─────────────────────────────────────┘
```

**Bước 3:** Chụp ảnh khuôn mặt
- Nhấn **Chụp ảnh khuôn mặt**
- Camera sẽ mở tự động
- **Đưa điện thoại/tablet cho nhân viên**
- Nhân viên hướng khuôn mặt vào camera (khoảng cách 30-50cm)
- Hệ thống tự động phát hiện và chụp khuôn mặt
- Hiển thị ảnh đã chụp để xác nhận

**Lưu ý khi chụp:**
- ✅ Nhân viên nhìn thẳng vào camera
- ✅ Ánh sáng đủ sáng
- ✅ Không đeo khẩu trang, kính râm
- ✅ Chỉ một người trong khung hình

**Bước 4:** Nhấn **LƯU**

**Kết quả:**
```
✅ Thêm nhân viên thành công!
```

#### 7.1.3 Chỉnh sửa thông tin nhân viên

**Bước 1:** Nhấn vào nhân viên trong danh sách

**Bước 2:** Chỉnh sửa thông tin cần thiết

**Có thể sửa:**
- ✅ Họ tên
- ✅ Email
- ✅ Số điện thoại
- ✅ Phòng ban
- ✅ Chức vụ

**Không thể sửa:**
- ❌ Tên đăng nhập (login_name)
- ❌ Ảnh chụp khuôn mặt

**Bước 3:** Nhấn **CẬP NHẬT**

#### 7.1.4 Xóa nhân viên

**Bước 1:** Vuốt sang trái trên nhân viên cần xóa

**Bước 2:** Nhấn **Xóa**

**Bước 3:** Xác nhận xóa


### 7.2 Xem tất cả logs chấm công

**Bước 1:** Vào **History**:
- **Check-in**: Xem logs check-in
- **Check-out**: Xem logs check-out
- **All**: Xem logs check-in

**Bước 2:** Lọc dữ liệu:
- 📅 **Ngày:** Chọn ngày cụ thể
- 📊 **Tháng:** Xem theo tháng
- 🔍 **Tìm kiếm:** Tìm theo tên

**Bước 3:** Xem danh sách logs
- Hiển thị giống bên **Nhân viên** và được xem toàn bộ nhân viên

### 7.3 Quản lý vi phạm

**Bước 1:** Vào **History* > **Violations**

**Bước 2:** Chọn thời gian:
- **Ngày**
- **Tháng**

**Bước 3:** Xem danh sách logs:
- **Đi trễ**: Vi phạm đi trễ
- **Về sớm**: Vi phạm về sớm
- **Auto checkout**: Vi phạm quên Check-out

**Hiển thị:**
-  Giống bên **Nhân viên** và được xem toàn bộ nhân viên

### 7.4 Cấu hình quy tắc chấm công

**Bước 1:** Vào **Settings** > **Time**

**Bước 2:** Chỉnh sửa cấu hình

**Các cài đặt:**

```
┌─────────────────────────────────────┐
│  ⚙️ CẤU HÌNH CHẤM CÔNG              │
├─────────────────────────────────────┤
│  👤 Customer name                   │              
│                                     │
│  📊 Sender email                    │           
│                                     │
│  📊 Recipient email 1               │
│                                     │
│  📊 Recipient email 2               │
│                                     │
│  📅 Ngày gửi                        │
│                                      │
│  🕐 Giờ gửi                         │
│                                     │
│  [LƯU CẤU HÌNH]                     │
└─────────────────────────────────────┘
```

**Bước 3:** Nhấn **LƯU CẤU HÌNH**


**Kết quả:**
```
✅ Cấu hình đã được cập nhật thành công!
```

---

## 8. Câu hỏi thường gặp

### 8.1 Về cấu hình Server 🆕

**Q: Tôi có thể lưu cấu hình server khi server chưa chạy không?**

A: **Có**, hoàn toàn được! Màn hình cấu hình server hoạt động offline:
- ✅ Nhập IP/Port và nhấn "Lưu" không cần server
- ✅ Cấu hình lưu vào thiết bị local (SharedPreferences)
- ✅ Server chỉ cần khi đăng nhập và sử dụng các chức năng sau

**Ví dụ:** Bạn có thể cấu hình app trước, server admin setup backend sau.

---

**Q: Test Connection có bắt buộc không?**

A: **Không bắt buộc**. Nút "Test Connection" chỉ để kiểm tra xem server có đang chạy không.
- Nếu server chưa sẵn sàng → Bỏ qua và nhấn "Lưu" trực tiếp
- Nếu muốn chắc chắn → Test trước khi lưu

---

**Q: Làm sao biết server đang chạy hay không?**

A: Có 3 cách:
1. Nhấn "Test Connection" trong app
2. Mở trình duyệt, vào `http://IP:Port/` (ví dụ: `http://192.168.1.100:8000/`)
3. Hỏi IT Admin

---

**Q: Tôi có thể thay đổi server sau khi đã cấu hình không?**

A: **Có**. Tại màn hình Login, nhấn nút "**Server Configuration**" ở phía dưới để thay đổi.

---

**Q: Tôi có thể nhập Domain thay vì IP không?**

A: **Có**, app có 2 mode riêng biệt:

**Mode 1: IP + Port**
- Nhập riêng IP và Port vào 2 field
- Dùng cho server local hoặc IP public
- Ví dụ: IP `192.168.1.100` + Port `8000`

**Mode 2: Domain**
- Nhập full URL trong 1 field duy nhất
- Tự động parse ra IP và Port
- Ví dụ: `http://app.azvision.ai:5000`

**Cách chọn mode:**
- Trong màn hình cấu hình, nhấn tab **"IP + Port"** hoặc **"Domain"**

---

**Q: Tôi nên dùng mode nào?**

A: **Tùy tình huống:**

**Dùng "IP + Port" khi:**
- ✅ Server trong mạng local (192.168.x.x)
- ✅ Bạn có IP public và port rõ ràng
- ✅ IT Admin cung cấp IP + Port riêng lẻ

**Dùng "Domain" khi:**
- ✅ Server có domain (face.company.com, app.azvision.ai)
- ✅ Server dùng HTTPS (có SSL certificate)
- ✅ IT Admin cung cấp full URL

**Ví dụ:**
- IT Admin cho: "192.168.1.100, port 8000" → Dùng mode **IP + Port**
- IT Admin cho: "https://face.company.com" → Dùng mode **Domain**

---

**Q: Nếu dùng mode Domain, tôi có cần nhập Port không?**

A: **Phụ thuộc vào URL:**

**Không cần nhập Port riêng** - Chỉ nhập full URL trong 1 field:
- `http://face.company.com` → App tự hiểu port 80
- `https://face.company.com` → App tự hiểu port 443
- `http://api.example.com:5000` → App tự hiểu port 5000

App sẽ tự động parse URL và lấy ra port.

**Khác với mode IP + Port:**
- Mode IP + Port: Phải nhập IP và Port riêng (2 field)
- Mode Domain: Nhập full URL (1 field), app tự parse

---

### 8.2 Về đăng nhập và tài khoản

**Q: Tại sao tôi không đăng nhập được?**

A: Kiểm tra:
- ✅ Tên đăng nhập đúng (phân biệt hoa/thường)
- ✅ Mật khẩu đúng (kiểm tra Caps Lock)
- ✅ Kết nối Internet ổn định
- ✅ Tài khoản chưa bị khóa

---

**Q: Tôi có thể đổi tên đăng nhập không?**

A: Không. Tên đăng nhập là duy nhất và không thể thay đổi. Nếu cần, Admin phải tạo tài khoản mới.

---

### 8.3 Về nhận diện khuôn mặt

**Q: Tại sao hệ thống không nhận diện được tôi?**

A: Nguyên nhân có thể:
- ❌ Ánh sáng quá tối hoặc chói
- ❌ Khuôn mặt nghiêng quá 15 độ
- ❌ Đeo khẩu trang/kính râm
- ❌ Tóc che mặt
- ❌ Khuôn mặt đã thay đổi nhiều so với lúc đăng ký

**Giải pháp:**
1. Chụp lại ở nơi có ánh sáng tốt
2. Nhìn thẳng vào camera
3. Bỏ khẩu trang/kính râm
4. Cập nhật lại ảnh khuôn mặt

---

**Q: Hệ thống có nhận diện được khi đeo khẩu trang không?**

A: Có, nhưng độ chính xác giảm. Hệ thống có model nhận diện cho khuôn mặt đeo khẩu trang

---

### 8.4 Về chấm công

**Q: Tôi quên check-out, phải làm sao?**

A: Hệ thống sẽ tự động check-out sau 60 phút (theo cấu hình). Ví dụ:
- Giờ ra: 17:30
- Auto checkout: 18:30
- Bạn sẽ nhận thông báo nhắc nhở lúc 17:30 (đến giờ checkout)
- Nếu không checkout, hệ thống tự động checkout lúc 18:30

**Lưu ý:** Quên checkout sẽ bị ghi nhận vi phạm.

---

**Q: Quota là gì? Hoạt động thế nào?**

A: Quota là số lần được phép đi trễ/về sớm trong tháng mà không bị tính vi phạm.

**Ví dụ:**
- Quota đi trễ: 3 lần/tháng
- Lần 1: Trễ 5 phút → Dùng quota (còn 2/3)
- Lần 2: Trễ 8 phút → Dùng quota (còn 1/3)
- Lần 3: Trễ 10 phút → Dùng quota (còn 0/3)
- Lần 4: Trễ 5 phút → **VI PHẠM** (hết quota)

Quota reset vào đầu tháng (ngày 1).

---

**Q: Grace period là gì?**

A: Grace period là khoảng thời gian cho phép bạn đi trễ/về sớm. Nếu trong grace period và còn quota thì sẽ dùng quota. Nếu vượt grace period thì vi phạm ngay.

**Ví dụ:**
- Giờ vào: 08:00
- Grace period: 10 phút
- Quota: 3/3
- Check-in 08:05 (trễ 5 phút): ✅ **Trong grace + còn quota** → Dùng quota (2/3)
- Check-in 08:15 (trễ 15 phút): ❌ **Vượt grace** → VI PHẠM ngay (không dùng quota)
- Check-in 08:05 khi hết quota (0/3): ❌ **Trong grace nhưng hết quota** → VI PHẠM

---

**Q: Tôi có thể check-in/out nhiều lần trong ngày không?**

A: Có, hệ thống hỗ trợ nhiều ca làm việc trong ngày. Số ca được ghi nhận tự động.

**Ví dụ:**
- Ca 1: 08:00 - 12:00 (4 giờ)
- Ca 2: 13:00 - 17:30 (4.5 giờ)
- Tổng: 8.5 giờ

---

**Q: GPS không hoạt động, tôi có check-in được không?**

A: Hệ thống yêu cầu GPS để ghi nhận vị trí. Nếu GPS không hoạt động:
- Bật GPS trong **Cài đặt** điện thoại
- Cho phép ứng dụng truy cập vị trí
- Hoặc liên hệ Admin để check-in thủ công

---

### 8.5 Về vi phạm

**Q: Vi phạm có ảnh hưởng gì đến lương/thưởng?**

A: Tùy chính sách công ty. Thông thường:
- Vi phạm được tổng hợp cuối tháng
- HR/Manager xem xét và quyết định
- Có thể ảnh hưởng đến: Lương, thưởng, đánh giá hiệu suất

---

**Q: Tôi có thể xem lịch sử vi phạm của mình không?**

A: Có. Vào **Menu** > **Vi phạm của tôi** để xem:
- Chi tiết từng lần vi phạm
- Lịch sử dùng quota

---

### 8.6 Về thông báo

**Q: Tôi không nhận được thông báo, tại sao?**

A: Kiểm tra:
1. **Cài đặt ứng dụng:**
   - Vào **Cài đặt** > **Face Attendance** > **Thông báo**
   - Bật **Cho phép thông báo**

2. **Cài đặt điện thoại:**
   - Android: **Cài đặt** > **Ứng dụng** > **Face Attendance** > **Thông báo** > Bật
   - iOS: **Settings** > **Notifications** > **Face Attendance** > Allow

3. **Kết nối Internet:**
   - Thông báo cần Internet để nhận

4. **Token FCM:**
   - Đăng nhập lại để cập nhật token

---

**Q: Tắt thông báo nhắc nhở có được không?**

A: Không khuyến nghị. Thông báo giúp bạn:
- Nhớ checkout đúng giờ
- Biết khi nào hết quota
- Được cảnh báo vi phạm

Nếu muốn tắt, vào **Cài đặt** > **Thông báo** và tắt.

---

## 9. Xử lý sự cố

### 9.1 Sự cố cấu hình Server 🆕

**❌ Lỗi: "Không thể kết nối" khi test connection**

**Nguyên nhân:**
- Địa chỉ IP hoặc Port không đúng
- Server không chạy
- Firewall chặn kết nối
- Không cùng mạng với server (nếu dùng IP local)

**Giải pháp:**
1. **Nếu chưa có server:** Bỏ qua "Test Connection" và nhấn "Lưu và Tiếp tục" trực tiếp
2. **Nếu có server:** Kiểm tra lại IP và Port với IT Admin
3. Đảm bảo server backend đang chạy
4. Nếu dùng IP local (192.168.x.x), kiểm tra cùng WiFi với server
5. Thử ping server từ thiết bị khác để xác nhận
6. Kiểm tra firewall server có mở port chưa

> 💡 **Lưu ý:** Test connection KHÔNG bắt buộc. Bạn có thể lưu cấu hình ngay cả khi server chưa chạy, và thử đăng nhập sau khi server sẵn sàng.

---

**❌ Lỗi: "Server phản hồi không hợp lệ"**

**Nguyên nhân:**
- IP/Port đúng nhưng không phải Face Attendance server
- Server chạy nhưng chưa khởi tạo đúng

**Giải pháp:**
1. Xác nhận với IT Admin đây có phải server Face Attendance không
2. Kiểm tra server backend đang chạy đúng ứng dụng

---

**❌ Không tìm thấy menu "Server Configuration"**

**Nguyên nhân:**
- Đã đăng nhập rồi

**Giải pháp:**
1. Vào màn hình **Đăng nhập**
2. Nhìn phía dưới nút "Change Password"
3. Nhấn nút "**Server Configuration**" (màu trắng nhạt)

---

**❌ Lỗi: "Không thể kết nối" khi dùng Domain**

**Nguyên nhân:**
- Port không đúng với loại kết nối (HTTP/HTTPS)
- Domain chưa trỏ đúng IP server
- DNS chưa resolve

**Giải pháp:**
1. **Kiểm tra Port:**
   - Server dùng HTTP → Port `80`
   - Server dùng HTTPS → Port `443`
   - Server custom → Hỏi IT Admin
2. **Test domain từ trình duyệt:**
   - Mở browser, thử vào `http://domain:port/`
   - Nếu browser cũng không kết nối được → DNS/server có vấn đề
3. **Thử dùng IP thay vì Domain** để xác định vấn đề
4. Liên hệ IT Admin kiểm tra DNS và firewall

**Ví dụ lỗi thường gặp:**
- ❌ Nhập: `https://face.company.com` + Port `80` → SAI (HTTPS nên dùng port 443)
- ✅ Nhập: `https://face.company.com` + Port `443` → ĐÚNG
- ✅ Nhập: `face.company.com` + Port `5000` → ĐÚNG (custom port)

---

### 9.2 Sự cố đăng nhập

**❌ Lỗi: "Sai tên đăng nhập hoặc mật khẩu"**

**Nguyên nhân:**
- Tên đăng nhập hoặc mật khẩu sai
- Caps Lock đang bật

**Giải pháp:**
1. Kiểm tra lại tên đăng nhập (phân biệt hoa/thường)
2. Kiểm tra mật khẩu (tắt Caps Lock)
3. Nếu quên mật khẩu, liên hệ HR/Admin

---

**❌ Lỗi: "Không thể kết nối đến server"**

**Nguyên nhân:**
- Không có Internet
- Server đang bảo trì
- IP server sai

**Giải pháp:**
1. Kiểm tra kết nối Internet (WiFi hoặc 4G)
2. Thử tắt/bật WiFi
3. Liên hệ IT/Admin để kiểm tra server

---

### 9.3 Sự cố camera

**❌ Lỗi: "Không thể mở camera"**

**Nguyên nhân:**
- Chưa cấp quyền Camera
- Camera bị ứng dụng khác sử dụng

**Giải pháp:**
1. Vào **Cài đặt** > **Ứng dụng** > **Face Attendance** > **Quyền**
2. Bật quyền **Camera**
3. Đóng các ứng dụng camera khác
4. Khởi động lại ứng dụng

---

**❌ Lỗi: "Camera bị mờ/không rõ"**

**Nguyên nhân:**
- Ống kính camera bẩn
- Ánh sáng kém

**Giải pháp:**
1. Lau sạch ống kính camera
2. Di chuyển đến nơi có ánh sáng tốt hơn

---

### 9.4 Sự cố nhận diện

**❌ Lỗi: "Không phát hiện khuôn mặt"**

**Nguyên nhân:**
- Khuôn mặt không trong khung hình
- Ánh sáng quá tối
- Khoảng cách quá xa

**Giải pháp:**
1. Đưa khuôn mặt vào giữa khung hình
2. Di chuyển đến nơi có ánh sáng tốt
3. Đứng gần hơn (30-50cm)

---

**❌ Lỗi: "Phát hiện nhiều khuôn mặt"**

**Nguyên nhân:**
- Có nhiều người trong khung hình

**Giải pháp:**
1. Yêu cầu người khác rời khỏi khung hình
2. Chỉ một người đứng trước camera tại một thời điểm

---

**❌ Lỗi: "Không nhận diện được"**

**Nguyên nhân:**
- Khuôn mặt thay đổi nhiều
- Chưa đăng ký khuôn mặt
- Độ chính xác thấp (< 65%)

**Giải pháp:**
1. Bỏ khẩu trang, kính râm
2. Nhìn thẳng vào camera (không nghiêng đầu)
3. Cập nhật lại ảnh khuôn mặt
4. Liên hệ Admin nếu vẫn lỗi

---

### 9.5 Sự cố GPS

**❌ Lỗi: "Không lấy được vị trí"**

**Nguyên nhân:**
- GPS chưa bật
- Chưa cấp quyền vị trí
- Ở trong nhà (tín hiệu GPS yếu)

**Giải pháp:**
1. Bật GPS trong **Cài đặt** điện thoại
2. Cấp quyền vị trí cho ứng dụng
3. Ra ngoài hoặc gần cửa sổ
4. Chờ 10-20 giây để GPS định vị

---

### 9.6 Sự cố thông báo

**❌ Lỗi: "Không nhận được thông báo"**

**Nguyên nhân:**
- Chưa bật thông báo
- Token FCM chưa cập nhật
- Không có Internet

**Giải pháp:**
1. Bật thông báo trong **Cài đặt**
2. Đăng nhập lại ứng dụng
3. Kiểm tra kết nối Internet

---

### 9.7 Sự cố hiệu suất

**❌ Ứng dụng chạy chậm**

**Nguyên nhân:**
- RAM thiết bị đầy
- Cache lớn

**Giải pháp:**
1. Đóng các ứng dụng khác
2. Vào **Cài đặt** > **Ứng dụng** > **Face Attendance** > **Xóa Cache**
3. Khởi động lại điện thoại

---

**❌ Ứng dụng bị crash/đóng đột ngột**

**Nguyên nhân:**
- Lỗi phần mềm
- Hết bộ nhớ

**Giải pháp:**
1. Cập nhật ứng dụng lên phiên bản mới nhất
2. Xóa cache và data
3. Gỡ cài đặt và cài lại
4. Báo lỗi cho IT/Admin

---

## 10. Liên hệ hỗ trợ

### 10.1 Kênh hỗ trợ

**📧 Email:**
- HR: hr@company.com
- IT Support: support@company.com

**📱 Hotline:**
- HR: 1900-xxxx (Ext: 101)
- IT: 1900-xxxx (Ext: 201)

**💬 Chat:**
- Zalo: [Link Zalo Group]
- Telegram: @company_support

### 10.2 Giờ hỗ trợ

**Thứ 2 - Thứ 6:**
- 08:00 - 12:00
- 13:00 - 17:30

**Thứ 7 - Chủ nhật:**
- Không hỗ trợ (trừ trường hợp khẩn cấp)

### 10.3 Quy trình báo lỗi

**Bước 1:** Ghi nhận thông tin lỗi:
- Thời gian xảy ra lỗi
- Mô tả lỗi (chụp màn hình nếu có thể)
- Thiết bị đang dùng (model, OS)
- Phiên bản ứng dụng

**Bước 2:** Liên hệ qua:
- Email (ưu tiên)
- Hotline (nếu khẩn cấp)

**Bước 3:** Cung cấp thông tin:
```
Họ tên: Nguyễn Văn A
Email: nguyenvana@company.com
Thiết bị: Samsung Galaxy S21 (Android 12)
Phiên bản app: 1.0.0
Lỗi: Không check-in được
Thời gian: 22/01/2026 08:05
Mô tả: Hệ thống báo "Không nhận diện được khuôn mặt"
        Đã thử 3 lần
Screenshot: [đính kèm]
```

**Bước 4:** Chờ phản hồi:
- Email: Trong vòng 2 giờ làm việc
- Hotline: Ngay lập tức


---

## Phụ lục

### A. Shortcuts & Tips

**Shortcuts:**
- **Ctrl + R:** Refresh dữ liệu
- **Vuốt xuống:** Pull to refresh
- **Vuốt sang trái:** Xóa item
- **Nhấn giữ:** Xem chi tiết

**Tips:**
- 💡 Check-in sớm 5-10 phút để tránh đi trễ
- 💡 Nhớ checkout đúng giờ để tránh vi phạm
- 💡 Bật thông báo để nhận nhắc nhở

### B. Bảng thuật ngữ

| Thuật ngữ | Tiếng Việt | Giải thích |
|-----------|------------|------------|
| Check-in | Chấm công vào | Ghi nhận giờ bắt đầu làm việc |
| Check-out | Chấm công ra | Ghi nhận giờ kết thúc làm việc |
| Grace Period | Thời gian cho phép | Khoảng thời gian được đi trễ/về sớm mà vẫn dùng quota |
| Quota | Hạn mức | Số lần được phép đi trễ/về sớm trong tháng |
| Violation | Vi phạm | Hành vi trễ/sớm vượt quá quy định |
| Auto Checkout | Tự động checkout | Hệ thống tự động check-out khi quên |
| Station | Trạm | Thiết bị đặt tại cổng công ty |
| FCM | Firebase Cloud Messaging | Dịch vụ gửi thông báo |
| GPS | Global Positioning System | Hệ thống định vị toàn cầu |

### C. Changelog

**Phiên bản 1.0.0** (22/01/2026)
- ✨ Phát hành phiên bản đầu tiên
- ✅ Đăng nhập/Đăng ký
- ✅ Nhận diện khuôn mặt
- ✅ Check-in/Check-out
- ✅ Quản lý vi phạm
- ✅ Hệ thống Quota
- ✅ Thông báo FCM
- ✅ Báo cáo

---
