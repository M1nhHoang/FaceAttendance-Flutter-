# Face Attendance — Ứng dụng di động Flutter

**Phiên bản:** 1.0.0 | **Cập nhật:** 14/01/2026 | **Trạng thái:** ✅ Phase 3 Hoàn thành

Ứng dụng di động hiện đại sử dụng công nghệ nhận diện khuôn mặt để quản lý chấm công và theo dõi thời gian làm việc. Xây dựng bằng Flutter, ứng dụng này hỗ trợ các nền tảng Android và iOS với đồng bộ dữ liệu thời gian thực, xác thực an toàn và các tính năng quản lý nhân viên toàn diện.

**Mục đích:** Hệ thống quản lý chấm công doanh nghiệp sử dụng công nghệ nhận diện khuôn mặt do AI cung cấp để tự động hóa check-in/check-out của nhân viên, theo dõi giờ làm việc, phát hiện vi phạm tự động, hợp lý hóa tính toán lương và ngăn chặn gian lận chấm công.

**🎉 Tính năng mới (Phase 3):**
- ✅ Hệ thống phát hiện và quản lý vi phạm chấm công tự động
- ✅ Grace period & Monthly quota cho linh hoạt quản lý
- ✅ Thông báo realtime khi có vi phạm
- ✅ Dashboard theo dõi vi phạm cho User & Admin
- ✅ Auto-checkout configuration
- ✅ **Cấu hình Server động** - Người dùng có thể nhập IP/Port server riêng trước khi login

---

## Mục lục

- [Giới thiệu](#giới-thiệu)
- [Tổng quan dự án](#tổng-quan-dự-án)
- [Ngăn xếp công nghệ](#ngăn-xếp-công-nghệ)
- [Cấu trúc dự án](#cấu-trúc-dự-án)
- [Tính năng](#tính-năng)
- [Luồng ứng dụng](#luồng-ứng-dụng)
- [Tích hợp API](#tích-hợp-api)
- [Cài đặt & Thiết lập](#cài-đặt--thiết-lập)
- [Quyền & Bảo mật](#quyền--bảo-mật)
- [Xây dựng & Triển khai](#xây-dựng--triển-khai)
- [Phát triển](#phát-triển)

---

## Giới thiệu

**Tên dự án:** Face Attendance  
**Phiên bản:** 1.0.0  
**Ngôn ngữ được hỗ trợ:** Tiếng Anh, Tiếng Việt  
**Nền tảng đích:** Thiết bị di động Android/iOS

### Các mục tiêu chính

- ✅ Tự động hóa chấm công nhân viên sử dụng nhận diện khuôn mặt
- ✅ Loại bỏ chấm công thủ công và giảm gian lận
- ✅ Cung cấp đồng bộ dữ liệu thời gian thực với máy chủ
- ✅ Hỗ trợ tính toán lương và tính lương toàn diện
- ✅ Tăng cường tính minh bạch và tuân thủ
- ✅ Cho phép theo dõi chấm công dựa trên vị trí địa lý
- ✅ Cung cấp kiểm soát truy cập dựa trên vai trò

### Đối tượng sử dụng

- **Doanh nghiệp & Tập đoàn** — Các tổ chức đa bộ phận
- **Sản xuất & Nhà máy** — Các cơ sở sản xuất quy mô lớn
- **Môi trường Văn phòng** — Không gian công ty và chuyên nghiệp
- **Các cơ sở Giáo dục** — Trường học và đại học
- **Bất kỳ tổ chức nào** yêu cầu quản lý chấm công tự động

---

## Tổng quan dự án

Face Attendance là một hệ thống quản lý chấm công dựa trên vai trò toàn diện, tận dụng công nghệ nhận diện khuôn mặt do AI cung cấp. Nó cung cấp ba vai trò người dùng riêng biệt với các tính năng phù hợp:

### Các vai trò người dùng

| Vai trò | Mục đích | Tính năng chính |
| **Station** | Kiosk/Thiết bị chấm công | Check-in/out bằng khuôn mặt, capture vị trí GPS |
| **User/Nhân viên** | Nhân viên thường | Check-in/out cá nhân, xem nhật ký chấm công |
| **Admin** | Quản trị viên hệ thống | Quản lý nhân viên, cấu hình, báo cáo, hoạt động hàng loạt |

### Các khả năng chính

- **Nhận diện khuôn mặt:** Phát hiện khuôn mặt ML Kit trên thiết bị
- **Tích hợp GPS:** Chấm công dựa trên vị trí với geofencing
- **Thông báo đẩy:** Firebase Cloud Messaging cho cảnh báo thời gian thực
- **Hỗ trợ ngoại tuyến:** Bộ nhớ đệm cục bộ với đồng bộ máy chủ
- **Đồng bộ thời gian thực:** Đồng bộ dữ liệu tự động với backend
- **Đa ngôn ngữ:** Giao diện hai ngôn ngữ (Tiếng Anh/Tiếng Việt)
- **Phát hiện bảo mật:** Phát hiện jailbreak/root để tăng cường bảo mật

---

## Ngăn xếp công nghệ

### Framework & Ngôn ngữ
- **Flutter:** ^3.8.1 - Framework di động đa nền tảng
- **Dart:** ^3.8.1 - Ngôn ngữ lập trình cho Flutter

### AI & Thị giác máy tính
- **google_mlkit_face_detection:** 0.10.0 - Nhận diện khuôn mặt Google ML Kit
- **image:** 4.1.7 - Thư viện xử lý hình ảnh
- **image_picker:** 1.0.7 - Chọn ảnh/video từ thiết bị
- **camera:** 0.10.5+6 - Truy cập phần cứng camera

### Dịch vụ định vị
- **geolocator:** 14.0.2 - Định vị GPS và địa vị
- **geocoding:** 4.0.0 - Chuyển đổi địa chỉ và tọa độ

### Mạng & Dữ liệu
- **http:** 1.4.0 - Client HTTP cho giao tiếp API
- **cached_network_image:** 3.3.1 - Bộ nhớ đệm và tối ưu hóa hình ảnh

### Cloud & Thông báo đẩy
- **firebase_core:** 4.2.1 - Khởi tạo lõi Firebase
- **firebase_messaging:** 16.0.4 - Firebase Cloud Messaging (FCM)
- **flutter_local_notifications:** 19.5.0 - Thông báo thiết bị cục bộ

### Quản lý tệp và Lưu trữ
- **path_provider:** 2.1.1 - Đường dẫn hệ thống tệp thiết bị
- **path:** 1.8.3 - Căn nắn thao tác đường dẫn
- **pdf:** 3.10.4 - Tạo tài liệu PDF
- **printing:** 5.12.0 - Chức năng in và xuất PDF
- **shared_preferences:** 2.2.2 - Lưu trữ key-value cục bộ (cấu hình server)

### Trải nghiệm người dùng
- **intl:** 0.20.2 - Quốc tế hóa và định dạng ngày tháng
- **audioplayers:** 6.5.1 - Phát lại âm thanh và thông báo
- **flutter_tts:** 4.2.3 - Chức năng chuyển văn bản thành giọng nói
- **permission_handler:** 12.0.1 - Quản lý quyền hệ thống
- **cupertino_icons:** 1.0.2 - Biểu tượng thiết kế iOS

### Bảo mật
- **flutter_jailbreak_detection:** 1.10.0 - Xác minh bảo mật thiết bị

---

## Cấu trúc dự án

```
FaceAttendanceApp_10_14_Tablet/
│
├── lib/                                  # Mã nguồn Dart
│   ├── main.dart                        # Điểm vào ứng dụng & Thiết lập Firebase
│   ├── globals.dart                     # Biến toàn cục & cấu hình ứng dụng
│   │
│   ├── models/                          # Data models (✅ Phase 3)
│   │   ├── attendance.dart             # Model dữ liệu chấm công (updated với violation fields)
│   │   ├── attendance_rule.dart        # ✅ Model quy tắc chấm công
│   │   ├── monthly_quota.dart          # ✅ Model quota tháng
│   │   ├── violation.dart              # ✅ Model vi phạm
│   │   └── models.dart                 # Export barrel file
│   │
│   ├── services/                        # API services (✅ Phase 3)
│   │   ├── rule_service.dart           # ✅ Service quản lý quy tắc
│   │   └── violation_service.dart      # ✅ Service quản lý vi phạm
│   │
│   ├── widgets/                         # Reusable widgets (✅ Phase 3)
│   │   ├── quota_indicator.dart        # ✅ Widget hiển thị quota (compact & detailed)
│   │   ├── violation_badge.dart        # ✅ Badge vi phạm (color-coded)
│   │   └── violation_notification_dialog.dart  # ✅ Dialog thông báo vi phạm
│   │
│   ├── login_page/
│   │   └── login_page.dart             # Giao diện xác thực người dùng và đăng nhập
│   │
│   ├── pages/
│   │   ├── home_page.dart              # Màn hình bảng điều khiển chính
│   │   ├── checkin_page.dart           # Giao diện check-in nhận diện khuôn mặt
│   │   ├── identification_page.dart    # ✅ Xác định khuôn mặt (tích hợp violation notification)
│   │   ├── userinfo_page.dart          # Thông tin hồ sơ người dùng
│   │   ├── logsin_page.dart            # Xem nhật ký lịch sử check-in
│   │   ├── logsout_page.dart           # Xem nhật ký lịch sử check-out
│   │   ├── logs_page.dart              # ✅ Nhật ký chấm công & Vi phạm (4 tabs: All/In/Out/Violations)
│   │   ├── employee_list_page.dart     # Admin: Quản lý danh sách nhân viên
│   │   ├── add_users_page.dart         # Admin: Thêm nhân viên mới
│   │   ├── create_account_page.dart    # Mẫu tạo tài khoản
│   │   ├── confirm_account_page.dart   # Màn hình xác nhận tài khoản
│   │   ├── email_page.dart             # Cài đặt cấu hình email
│   │   └── config_time_page.dart       # ✅ Admin: Cấu hình Rules & Quản lý Vi phạm
│   │
│   └── assets/
│       ├── fonts/                      # Kiểu chữ tùy chỉnh
│       │   └── Roboto-Regular.ttf
│       ├── logo1.png                   # Logo ứng dụng
│       ├── logo2.png                   # Logo thay thế
│       └── beep-08b.wav                # Âm thanh thông báo
│
├── android/                             # Mã nền tảng Android
│   ├── app/
│   │   ├── src/                        # Tệp nguồn Android
│   │   ├── build.gradle.kts            # Cấu hình Gradle cấp ứng dụng
│   │   └── google-services.json        # Cấu hình Firebase cho Android
│   ├── build.gradle.kts                # Gradle cấp dự án
│   ├── gradle.properties               # Thuộc tính Gradle
│   ├── settings.gradle.kts             # Cài đặt Gradle
│   ├── gradlew & gradlew.bat           # Tập lệnh Gradle wrapper
│   ├── local.properties                # Đường dẫn SDK cục bộ
│   └── key.properties                  # Cấu hình khoá ký
│
├── ios/                                 # Mã nền tảng iOS
│   ├── Runner.xcworkspace/             # Không gian làm việc iOS
│   ├── Runner.xcodeproj/               # Dự án Xcode
│   ├── Runner/                         # Tệp ứng dụng iOS
│   ├── RunnerTests/                    # Kiểm tra đơn vị iOS
│   └── Flutter/                        # Tích hợp động cơ Flutter
│
├── web/                                 # Tệp nền tảng web (nếu được bật)
│   ├── index.html                      # Điểm vào web
│   ├── manifest.json                   # Bản kê khai PWA
│   └── icons/                          # Biểu tượng ứng dụng web
│
├── windows/                             # Nền tảng Windows (nếu được bật)
├── macos/                               # Nền tảng macOS (nếu được bật)
├── linux/                               # Nền tảng Linux (nếu được bật)
│
├── build/                               # Đầu ra xây dựng (được tạo)
│   └── app/                            # Tạo phẩm xây dựng ứng dụng
│
├── test/                                # Kiểm tra đơn vị và widget
│   └── widget_test.dart
│
├── pubspec.yaml                         # Phụ thuộc Flutter và tài sản
├── pubspec.lock                         # Tệp khoá phiên bản phụ thuộc
├── analysis_options.yaml                # Cấu hình phân tích Dart
├── README.md                            # Tệp này
├── flutter_application_1.iml            # Tệp dự án IntelliJ
└── .gitignore                           # Quy tắc bỏ qua Git
```

---

## Tính năng

### Xác thực & Ủy quyền
- Đăng nhập an toàn với xác thực tên người dùng/mật khẩu
- Xác thực dựa trên token cho các cuộc gọi API
- Kiểm soát truy cập dựa trên vai trò (Station, User, Admin)
- Quản lý mật khẩu và xác nhận tài khoản
- Xác minh tài khoản dựa trên email

### 🔧 Cấu hình Server động - 🆕 Phase 3
- ✅ Màn hình cấu hình server xuất hiện khi mở app lần đầu
- ✅ Người dùng nhập địa chỉ IP và Port của server riêng
- ✅ Test connection trước khi lưu cấu hình
- ✅ Validation IP và Port với feedback trực quan
- ✅ Lưu cấu hình local bằng SharedPreferences
- ✅ Cho phép thay đổi server bất kỳ lúc nào từ màn hình Login
- ✅ Một app phục vụ nhiều khách hàng với server khác nhau
- ✅ Không cần hardcode server URL cho từng deployment

### Nhận diện khuôn mặt
- Phát hiện khuôn mặt thời gian thực sử dụng Google ML Kit
- Nhận diện khuôn mặt trên thiết bị để bảo vệ quyền riêng tư
- Chụp và xác minh khuôn mặt
- Nhiều lần thử chụp ảnh
- Hệ thống xác định danh tính độ chính xác cao

### Theo dõi vị trí
- Chụp vị trí GPS trong quá trình check-in/out
- Xác minh dựa trên địa vị
- Mã hoá địa chỉ và chuyển đổi tọa độ
- Theo dõi lịch sử vị trí

### Quản lý người dùng (Admin)
- Tạo và quản lý tài khoản nhân viên
- Danh sách nhân viên và xem thư mục
- Hoạt động hàng loạt của người dùng
- Chỉnh sửa thông tin nhân viên
- Quy trình làm việc xác nhận tài khoản

### 🔔 Quản lý Quy tắc & Vi phạm (Admin) - ✅ Phase 3
- ✅ Cấu hình quy tắc chấm công (giờ làm việc, ngưỡng muộn/sớm)
- ✅ Thiết lập Grace Period cho đi muộn và về sớm (phút cho phép không tính vi phạm)
- ✅ Quản lý Monthly Quota (số lần đi muộn/về sớm cho phép mỗi tháng)
- ✅ Cấu hình Auto Checkout Offset (thời gian tự động checkout)
- ✅ Cấu hình Working Days (các ngày làm việc trong tuần)
- ✅ Xem tất cả vi phạm của nhân viên với filtering & pagination
- ✅ Theo dõi quota sử dụng của từng nhân viên
- ✅ Lọc vi phạm theo loại (Late Check-in/Early Leave/Missing Checkout)
- ✅ Dashboard quản lý violations tổng thể

### 📊 Theo dõi Vi phạm (User) - ✅ Phase 3
- ✅ Xem vi phạm cá nhân trong tab Violations với UI trực quan
- ✅ Hiển thị quota còn lại (late/early leave) với progress bars
- ✅ Nhận thông báo realtime khi có vi phạm ngay sau check-in
- ✅ Dialog thông báo chi tiết với màu sắc phân biệt mức độ vi phạm
- ✅ Lịch sử vi phạm với phân trang và filtering
- ✅ Badge màu sắc cho từng loại vi phạm (đỏ: vi phạm, cam: dùng quota)
- ✅ Quota indicator hiển thị số lần còn lại trong tháng

### Nhật ký chấm công
- Ghi lại check-in/check-out
- Lịch sử chấm công có bộ lọc
- Tab riêng cho Vi phạm (Check-in/All/Check-out/Violations)
- Xem nhật ký hàng ngày, hàng tuần và hàng tháng
- Xuất báo cáo chấm công sang PDF
- Lọc dựa trên thời gian và tìm kiếm

### Cấu hình (Admin)
- Đặt giờ làm việc và lịch biểu
- Cấu hình ngưỡng đến trễ và rời sớm
- Thiết lập Grace Period (phút cho phép muộn/sớm không bị tính vi phạm)
- Quản lý Monthly Quota (số lần vi phạm cho phép mỗi tháng)
- Cấu hình Auto Checkout Offset
- Quản lý ngày làm việc
- Cấu hình báo cáo dựa trên email
- Tạo báo cáo hàng tháng tự động

### Thông báo
- Tích hợp Firebase Cloud Messaging (FCM)
- Thông báo đẩy cục bộ
- Gửi cảnh báo thời gian thực
- Âm thanh thông báo tùy chỉnh
- Xử lý thông báo nền

### Quốc tế hóa
- Hỗ trợ đa ngôn ngữ (Tiếng Anh & Tiếng Việt)
- Định dạng ngày/giờ nhận biết địa phương
- Các phần tử giao diện dịch

### Tính năng Khả năng tiếp cận
- Phản hồi chuyển văn bản thành giọng nói
- Thông báo âm thanh
- Hướng dẫn bằng giọng nói cho các hoạt động

### Tính năng Bảo mật
- Xác minh bảo mật thiết bị
- Phát hiện jailbreak/root
- Quản lý token an toàn
- Giao tiếp API HTTPS
- Mã hóa yêu cầu/obfuscation

---

## Luồng ứng dụng

### Luồng xác thực
```
Người dùng mở ứng dụng
    ↓
Kiểm tra token đã lưu
    ↓
Token hợp lệ?
    ├─ CÓ → Chuyển đến Trang chủ
    └─ KHÔNG → Hiển thị màn hình Đăng nhập
        ↓
    Nhập thông tin xác thực
        ↓
    POST /login
        ↓
    Xác thực & Trả về Token
        ↓
    Lưu Token vào Globals
        ↓
    Chuyển đến Trang chủ
```

### Luồng Check-in/Check-out
```
Người dùng mở Check-in
    ↓
Yêu cầu quyền Camera
    ↓
Chụp ảnh khuôn mặt
    ↓
Lấy vị trí GPS
    ↓
Xử lý hình ảnh bằng ML Kit
    ↓
Trích xuất tọa độ khuôn mặt
    ↓
POST /recognize (với khuôn mặt, vị trí, dấu thời gian)
    ↓
Server xác thực khuôn mặt
    ↓
Chấm công được ghi lại
    ↓
Hiển thị Thành công/Thất bại
```

### Luồng quản lý Admin
```
Bảng điều khiển Admin
    ├─ Quản lý nhân viên
    │   ├─ Tạo nhân viên mới
    │   ├─ Xem danh sách nhân viên
    │   └─ Chỉnh sửa thông tin nhân viên
    │
    ├─ Báo cáo chấm công
    │   ├─ Xem tất cả nhật ký
    │   ├─ Lọc theo ngày/nhân viên
    │   └─ Xuất sang PDF
    │
    └─ Cấu hình
        ├─ Đặt giờ làm việc
        ├─ Cấu hình báo cáo email
        └─ Quản lý quy tắc chấm công
```

### Luồng thông báo
```
Máy chủ Firebase
    ↓
Gửi tin nhắn FCM
    ↓
Bộ xử lý Firebase Messaging
    ↓
Tạo thông báo cục bộ
    ↓
Hiển thị cho người dùng
    ↓
Tương tác của người dùng (nếu nhấp)
```

---

## Tích hợp API

### Cấu hình cơ sở
- **Giao thức:** HTTP/HTTPS
- **Định dạng:** JSON
- **Xác thực:** Token dựa (Bearer token trong tiêu đề)
- **Xử lý lỗi:** Mã trạng thái HTTP tiêu chuẩn

### Các điểm cuối cốt lõi

| Điểm cuối | Phương thức | Mục đích | Tham số |
|----------|----------|---------|--------|
| `/login` | POST | Xác thực người dùng | tên người dùng, mật khẩu |
| `/change_password` | POST | Cập nhật mật khẩu | tên người dùng, mật khẩu hiện tại, mật khẩu mới |
| `/register` | POST | Đăng ký người dùng | tên người dùng, mật khẩu, họ tên, ID nhân viên, điện thoại, chức vụ, email |
| `/register_info` | GET | Lấy chi tiết đăng ký | người dùng (tham số truy vấn) |
| `/recognize_station` | POST | Nhận diện khuôn mặt Station | ID người dùng, lat, lng, dấu thời gian, vị trí, hình ảnh |
| `/recognize` | POST | Nhận diện khuôn mặt người dùng (trả về violation nếu có) | ID người dùng, tên người dùng, lat, lng, dấu thời gian, vị trí, hình ảnh |
| `/users_info` | GET | Danh sách nhân viên | trang, giới hạn |
| `/attendance_config` | POST | Cấu hình cài đặt công việc | giờ bắt đầu, giờ kết thúc, ngưỡng trễ, ngưỡng rời sớm, ngày làm việc |
| `/logs` | GET | Nhật ký chấm công | người dùng (tùy chọn), trang, giới hạn |
| `/config` | GET | Lấy cấu hình | email, cài đặt lịch biểu |
| `/api/v1/rules` | GET | ✅ Lấy quy tắc chấm công hiện tại | - |
| `/api/v1/rules` | POST | ✅ Cập nhật quy tắc chấm công (Admin) | start_time, end_time, late_grace_minutes, early_leave_grace_minutes, allowed_late_times_per_month, allowed_early_leave_per_month, auto_checkout_offset_minutes, working_days |
| `/api/v1/rules/history` | GET | ✅ Lấy lịch sử thay đổi rules (Admin) | page, limit |
| `/api/v1/violations` | GET | ✅ Lấy tất cả vi phạm (Admin) | start_date, end_date, violation_type, user_name, page, limit |
| `/api/v1/violations/my` | GET | ✅ Lấy vi phạm của user hiện tại | start_date, end_date, violation_type, page, limit |
| `/api/v1/violations/quota/my` | GET | ✅ Lấy quota còn lại của user | - |
| `/api/v1/violations/quota/all` | GET | ✅ Lấy quota của tất cả users (Admin) | page, limit |

### Định dạng yêu cầu/Phản hồi

**Phản hồi thành công điển hình:**
```json
{
  "status": "success",
  "message": "Operation completed",
  "data": { ... }
}
```

**Phản hồi lỗi điển hình:**
```json
{
  "status": "error",
  "message": "Error description",
  "code": "ERROR_CODE"
}
```

---

## Cài đặt & Thiết lập

### Điều kiện tiên quyết

- **Flutter SDK:** Phiên bản 3.8.1 hoặc cao hơn
- **Dart SDK:** Phiên bản 3.8.1 hoặc cao hơn
- **Android:** Mức API SDK 24 hoặc cao hơn
- **iOS:** Phiên bản 12.0 hoặc cao hơn
- **Git:** Để kiểm soát phiên bản

### Bước 1: Sao chép kho lưu trữ
```bash
git clone <repository-url>
cd FaceAttendanceApp_10_14_Tablet
```

### Bước 2: Cài đặt phụ thuộc
```bash
flutter pub get
```

### Bước 3: Cấu hình Firebase
1. Tải xuống `google-services.json` từ Bảng điều khiển Firebase
2. Đặt trong thư mục `android/app/` cho Android
3. Tải xuống `GoogleService-Info.plist` từ Bảng điều khiển Firebase
4. Đặt trong thư mục `ios/Runner/` cho iOS

### Bước 4: Cấu hình URL Backend

**Phương án 1: Cấu hình trong app (Khuyến nghị)**
- Khi chạy app lần đầu, màn hình "Cấu hình Server" sẽ hiện ra
- Người dùng nhập địa chỉ IP và Port của server
- App sẽ lưu cấu hình này và tự động kết nối tới server đã cấu hình
- **Ưu điểm:** Một app cho nhiều khách hàng, không cần build lại cho từng server

**Phương án 2: Hardcode trong code (Cho development)**
- Chỉnh sửa `lib/config/app_config.dart` và đặt IP máy chủ backend mặc định:
```dart
static const String PRODUCTION_SERVER = "http://your-server-ip:port";
static const String DEV_SERVER = "http://your-dev-server-ip:port";
```
- **Lưu ý:** Nếu người dùng đã cấu hình server trong app, cấu hình đó sẽ được ưu tiên

### Bước 5: Chạy ứng dụng

**Để phát triển:**
```bash
flutter run
```

**Cho thiết bị cụ thể:**
```bash
flutter devices                    # Liệt kê thiết bị khả dụng
flutter run -d <device-id>        # Chạy trên thiết bị cụ thể
```

**Cho bản xem trước bản dựng phát hành:**
```bash
flutter run --release
```

### Bước 6: Xác minh thiết lập
- Đăng nhập với thông tin xác thực thử nghiệm
- Kiểm tra nhận diện khuôn mặt (yêu cầu camera)
- Kiểm tra quyền vị trí GPS
- Xác minh thông báo Firebase

---

## Quyền & Bảo mật

### Quyền hệ thống bắt buộc

Ứng dụng yêu cầu các quyền sau:

| Quyền | Mục đích | Nền tảng |
|-------|---------|----------|
| **Camera** | Chụp và xác minh nhận diện khuôn mặt | Android/iOS |
| **Vị trí** | Tọa độ GPS để xác minh chấm công | Android/iOS |
| **Bộ lưu trữ** | Lưu ảnh, dữ liệu bộ nhớ đệm, xuất báo cáo | Android/iOS |
| **Micrô** | Ghi âm (tùy chọn cho các tính năng trong tương lai) | Android/iOS |
| **Thông báo** | Thông báo đẩy và cảnh báo | Android/iOS |
| **Internet** | Giao tiếp API và đồng bộ dữ liệu | Android/iOS |

### Thực hành bảo mật tốt nhất

1. **Giao tiếp API**
   - Sử dụng HTTPS cho tất cả các cuộc gọi API
   - Thực hiện ghim chứng chỉ
   - Xác thực chứng chỉ SSL

2. **Lưu trữ dữ liệu**
   - Lưu trữ token trong bộ lưu trữ thiết bị an toàn
   - Mã hóa dữ liệu nhạy cảm cục bộ
   - Xóa dữ liệu nhạy cảm khi đăng xuất

3. **Bảo mật thiết bị**
   - Kiểm tra jailbreak/root (được bật)
   - Xác minh tính toàn vẹn thiết bị
   - Ngăn chặn truy cập trái phép

4. **Bảo mật mã**
   - Sử dụng obfuscation cho bản dựng phát hành
   - Thực hiện ký mã
   - Kiểm tra bảo mật định kỳ

### Yêu cầu quyền

Ứng dụng yêu cầu quyền động:
```dart
// Quyền camera
await Permission.camera.request();

// Quyền vị trí
await Permission.location.request();

// Quyền ảnh/Bộ lưu trữ
await Permission.photos.request();
```

---

## Xây dựng & Triển khai

### Bản dựng Android

**APK gỡ lỗi:**
```bash
flutter build apk --debug
```

**APK phát hành:**
```bash
flutter build apk --release
```

**Gói ứng dụng (cho Play Store):**
```bash
flutter build appbundle --release
```

**Có Obfuscation:**
```bash
flutter build appbundle --release --obfuscate --split-debug-info=build/debug
```

**Tạo khoá ký:**
```bash
keytool -genkey -v -keystore ~/my-release-key.keystore -keyalg RSA -keysize 2048 -validity 10000 -alias my-key-alias
```

### Bản dựng iOS

**Bản dựng gỡ lỗi:**
```bash
flutter build ios --debug
```

**Bản dựng phát hành:**
```bash
flutter build ios --release
```

**Lưu trữ cho App Store:**
```bash
flutter build ios --release
open ios/Runner.xcworkspace
# Lưu trữ trong Xcode: Product → Archive
```

### Danh sách kiểm tra phát hành

- [ ] Cập nhật phiên bản trong `pubspec.yaml`
- [ ] Kiểm tra tất cả các tính năng trên thiết bị thực
- [ ] Xác minh điểm cuối API chính xác
- [ ] Kiểm tra cấu hình Firebase
- [ ] Xem xét cài đặt bảo mật
- [ ] Cập nhật tài liệu
- [ ] Kiểm tra chức năng ngoại tuyến
- [ ] Xác minh tất cả quyền hoạt động
- [ ] Chạy phân tích mã: `flutter analyze`
- [ ] Xây dựng và kiểm tra phiên bản phát hành

---

## Phát triển

### Phân tích mã
```bash
flutter analyze
dart analyze
```

### Định dạng mã
```bash
dart format lib/
flutter format lib/
```

### Chạy các thử nghiệm
```bash
flutter test
```

### Thực hành cấu trúc dự án tốt nhất

- **Models:** Data classes với JSON serialization
- **Services:** API integration và business logic
- **Widgets:** Reusable UI components
- **Pages:** Màn hình hoàn chỉnh với logic của chúng
- **Globals:** Cấu hình và trạng thái toàn ứng dụng
- **main.dart:** Khởi tạo ứng dụng và thiết lập Firebase
- **Tài sản:** Hình ảnh, phông chữ, âm thanh được sắp xếp theo loại

### Các tác vụ phát triển phổ biến

**Thêm model mới:**
1. Tạo file trong `lib/models/`
2. Implement JSON serialization (fromJson/toJson)
3. Export trong `lib/models/models.dart`

**Thêm service mới:**
1. Tạo file trong `lib/services/`
2. Implement API calls với error handling
3. Sử dụng `globals.API_BASE_URL` cho endpoints

**Thêm widget mới:**
1. Tạo file trong `lib/widgets/`
2. Extend `StatelessWidget` hoặc `StatefulWidget`
3. Import và sử dụng trong pages

**Thêm trang mới:**
1. Tạo tệp trong `lib/pages/`
2. Mở rộng `StatefulWidget` hoặc `StatelessWidget`
3. Triển khai xây dựng và logic
4. Điều hướng từ trang chủ bằng cách sử dụng `Navigator.push()`

**Thêm quyền mới:**
1. Cập nhật `AndroidManifest.xml` (Android)
2. Cập nhật `Info.plist` (iOS)
3. Yêu cầu quyền bằng cách sử dụng `permission_handler`
4. Xử lý phản hồi quyền

**Thêm tính năng Firebase:**
1. Cập nhật `google-services.json` và `GoogleService-Info.plist`
2. Nhập gói Firebase
3. Khởi tạo trong `main.dart` trước `runApp()`
4. Triển khai tính năng trong các màn hình tương ứng

### Lệnh hữu ích

```bash
flutter clean              # Làm sạch các tạo phẩm xây dựng
flutter doctor            # Kiểm tra môi trường phát triển
flutter devices           # Liệt kê thiết bị đã kết nối
flutter pub upgrade       # Nâng cấp tất cả phụ thuộc
flutter pub outdated      # Kiểm tra gói lỗi thời
flutter build apk --profile  # Xây dựng với cấu hình
```

---

## Ghi chú cho nhà phát triển

### Biến cấu hình
Các biến chính trong `lib/globals.dart`:
- `gIPAddress` — URL máy chủ backend (format: "host:port")
- `gUserLogin` — Người dùng đã đăng nhập hiện tại
- `gFcmToken` — Firebase Cloud Messaging token
- `API_BASE_URL` — Computed getter: "http://$gIPAddress/api/v1"
- `API_ROOT` — Computed getter: "http://$gIPAddress"

### Architecture Pattern
- **MVC-like:** Pages chứa UI và logic, Services xử lý API
- **Separation of Concerns:** Models, Services, Widgets tách biệt
- **Stateful Management:** Sử dụng StatefulWidget với setState()
- **API Integration:** Centralized trong services với error handling

### New Features (Phase 3)
**Violation Management:**
- Automatic violation detection khi check-in/checkout
- Grace period và monthly quota configuration
- Real-time violation notifications
- Admin dashboard để xem tất cả violations
- User dashboard để tracking vi phạm cá nhân

**Components:**
- `QuotaIndicator`: Hiển thị quota còn lại với progress bars
- `ViolationBadge`: Color-coded badges cho loại vi phạm
- `ViolationNotificationDialog`: Dialog thông báo vi phạm sau check-in

### Các vấn đề phổ biến & Giải pháp

**Camera không hoạt động:**
- Xác minh quyền camera được cấp
- Kiểm tra phần cứng camera thiết bị
- Đảm bảo camera không được sử dụng bởi ứng dụng khác

**Vấn đề vị trí:**
- Bật GPS trên thiết bị
- Kiểm tra quyền vị trí
- Xác minh tín hiệu GPS khả dụng

**Firebase không được khởi tạo:**
- Xác minh google-services.json ở vị trí chính xác
- Kiểm tra cấu hình dự án Firebase
- Xây dựng lại ứng dụng: `flutter clean && flutter pub get`

### Tối ưu hóa hiệu suất

- Sử dụng `cached_network_image` để lưu hình ảnh vào bộ nhớ đệm
- Thực hiện nén hình ảnh trước khi tải lên
- Sử dụng `RepaintBoundary` cho các widget đắt tiền
- Cấu hình với `flutter run --profile`

---

## Hỗ trợ & Liên hệ

Nếu có vấn đề, câu hỏi hoặc đóng góp:
- Xem xét tài liệu dự án
- Kiểm tra trình theo dõi vấn đề
- Liên hệ với nhóm phát triển

---

---

## 📦 Hướng dẫn Git

### 🔒 Lưu ý bảo mật Repository

**Repository này là PRIVATE** - Các file config được include để team có thể test đầy đủ:
- ✅ `android/app/google-services.json` - Firebase config
- ✅ `android/key.properties` - Android signing keys  
- ✅ `ios/Runner/GoogleService-Info.plist` - iOS Firebase config
- ✅ Các file `.iml` - IntelliJ project files

**⚠️ QUAN TRỌNG:** 
- Đảm bảo repository luôn ở chế độ **PRIVATE**
- Không share code ra ngoài team
- Nếu cần public repository, phải tạo `.gitignore` nghiêm ngặt hơn

### Thiết lập Repository

1. **Khởi tạo Git repository (nếu chưa có):**
```bash
git init
```

2. **Thêm remote repository:**
```bash
# Thay your-username và repo-name bằng thông tin thực tế
git remote add origin 
```

3. **Cấu hình thông tin người dùng:**
```bash
git config user.name "Tên của bạn"
git config user.email "email@example.com"
```

### Commit code lên Git

```bash
# Thêm tất cả file (trừ file trong .gitignore)
git add .

# Kiểm tra file sẽ được commit
git status

# Commit với message
git commit -m "Initial commit: Face Attendance Flutter App"

# Push lên GitHub (branch main)
git push -u origin main

# Hoặc nếu dùng branch master
git push -u origin master
```

### Workflow phát triển

```bash
# Tạo branch mới cho tính năng
git checkout -b feature/ten-tinh-nang

# Sau khi code xong, commit
git add .
git commit -m "Add: mô tả tính năng"

# Push branch lên remote
git push -u origin feature/ten-tinh-nang

# Merge vào main sau khi review
git checkout main
git merge feature/ten-tinh-nang
git push origin main
```

### Các lệnh Git hữu ích

```bash
# Xem lịch sử commit
git log --oneline

# Xem thay đổi chưa commit
git diff

# Hủy thay đổi file
git checkout -- filename

# Pull code mới nhất
git pull origin main

# Xem các branch
git branch -a

# Xóa branch local
git branch -d branch-name
```

### Cấu trúc Commit Message

Sử dụng quy ước:
- `Add:` - Thêm tính năng mới
- `Fix:` - Sửa lỗi
- `Update:` - Cập nhật tính năng
- `Refactor:` - Tái cấu trúc code
- `Docs:` - Cập nhật documentation
- `Style:` - Format code, không thay đổi logic

Ví dụ:
```bash
git commit -m "Add: Face recognition feature for check-in"
git commit -m "Fix: GPS location not updating correctly"
git commit -m "Update: Improve violation detection algorithm"
```

### Clone Repository (cho thành viên team mới)

```bash
# Clone repository (cần quyền truy cập private repo)
git clone 
cd face-attendance-app

# Cài đặt dependencies
flutter pub get

# Chạy app (tất cả config đã có sẵn)
flutter run

# Build release Android
flutter build apk --release
```

**Thành viên mới cần:**
1. Được thêm vào private repository trên GitHub
2. Clone project về máy
3. Chạy `flutter pub get` 
4. Có thể test ngay - không cần config thêm

---

## 🎯 Phase 3 Implementation Details


### ✅ Hoàn thành (Flutter Frontend):
- Models: AttendanceRule, MonthlyQuota, Violation
- Services: RuleService, ViolationService
- Widgets: QuotaIndicator, ViolationBadge, ViolationNotificationDialog
- Pages: Updated identification_page, logs_page, config_time_page
- Features: Violation detection, notifications, quota tracking

### ⏳ Cần triển khai (Backend):
- API Endpoints: `/api/v1/rules/*`, `/api/v1/violations/*`
- Services: violation_service.py, rule_service.py, auto_checkout_service.py
- Database: attendance_rules, employee_monthly_quota, attendance_violations tables
- Cron jobs: Auto-checkout scheduler

---


