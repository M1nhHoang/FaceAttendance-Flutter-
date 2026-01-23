# Tài liệu Flutter Frontend - Face Attendance App

**Phiên bản:** 1.0.0  
**Cập nhật:** 21/01/2026  
**Framework:** Flutter ^3.8.1  
**Ngôn ngữ:** Dart ^3.8.1

---

## Mục lục

1. [Tổng quan](#1-tổng-quan)
2. [Cấu trúc dự án](#2-cấu-trúc-dự-án)
3. [Dependencies & Packages](#3-dependencies--packages)
4. [Kiến trúc ứng dụng](#4-kiến-trúc-ứng-dụng)
5. [State Management](#5-state-management)
6. [Routing & Navigation](#6-routing--navigation)
7. [Các trang chính (Pages)](#7-các-trang-chính-pages)
8. [Models & Data](#8-models--data)
9. [Services](#9-services)
10. [API Integration](#10-api-integration)
11. [Firebase & Push Notifications](#11-firebase--push-notifications)
12. [Camera & Face Detection](#12-camera--face-detection)
13. [GPS & Location Services](#13-gps--location-services)
14. [Permissions](#14-permissions)
15. [Assets & Resources](#15-assets--resources)
16. [Hướng dẫn Setup](#16-hướng-dẫn-setup)
17. [Build & Deployment](#17-build--deployment)
18. [Best Practices](#18-best-practices)
19. [Troubleshooting](#19-troubleshooting)

---

## 1. Tổng quan

### 1.1 Giới thiệu

Face Attendance là một ứng dụng di động Flutter dành cho quản lý chấm công dựa trên nhận diện khuôn mặt. Ứng dụng hỗ trợ 3 vai trò người dùng:

- **Station**: Thiết bị đặt tại cổng/trạm để nhân viên check-in/check-out
- **User/Employee**: Nhân viên thường sử dụng để chấm công cá nhân
- **Admin**: Quản trị viên quản lý hệ thống, nhân viên, báo cáo

### 1.2 Tính năng chính

- ✅ Đăng nhập/Đăng ký với xác thực email
- ✅ Nhận diện khuôn mặt real-time (Google ML Kit)
- ✅ Check-in/Check-out với GPS location
- ✅ Quản lý nhân viên (Admin)
- ✅ Xem logs chấm công (Check-in, Check-out)
- ✅ Phát hiện và quản lý vi phạm
- ✅ Push notifications (Firebase FCM)
- ✅ Tạo và xuất PDF báo cáo
- ✅ Cấu hình thời gian làm việc
- ✅ Text-to-speech feedback
- ✅ Multi-language support (EN/VI)

### 1.3 Nền tảng hỗ trợ

- **Android**: API Level 21+ (Android 5.0+)
- **iOS**: iOS 12.0+
- **Development**: Windows, macOS, Linux

---

## 2. Cấu trúc dự án

### 2.1 Sơ đồ thư mục

```
lib/
├── main.dart                    # Entry point của ứng dụng
├── globals.dart                 # Biến global (gIPAddress, gUserLogin, gFcmToken)
├── config/                      # Configuration files
├── login_page/                  # Các màn hình đăng nhập
│   ├── login_page.dart         # Màn hình đăng nhập
│   ├── register_page.dart      # Màn hình đăng ký
│   └── change_password_page.dart
├── pages/                       # Các màn hình chính
│   ├── home_page.dart          # Trang chủ (Station/User/Admin)
│   ├── checkin_page.dart       # Check-in với face detection
│   ├── identification_page.dart # Nhận diện khuôn mặt (Station)
│   ├── employee_list_page.dart # Danh sách nhân viên (Admin)
│   ├── add_users_page.dart     # Thêm nhân viên (Admin)
│   ├── userinfo_page.dart      # Thông tin cá nhân
│   ├── logs_page.dart          # Tất cả logs
│   ├── logsin_page.dart        # Logs check-in
│   ├── logsout_page.dart       # Logs check-out
│   ├── config_time_page.dart   # Cấu hình thời gian
│   ├── email_page.dart         # Email management
│   ├── create_account_page.dart
│   └── confirm_account_page.dart
├── models/                      # Data models
│   ├── user.dart
│   ├── attendance.dart
│   ├── violation.dart
│   └── ...
├── services/                    # Business logic services
│   ├── api_service.dart        # HTTP API calls
│   ├── fcm_service.dart        # Firebase Cloud Messaging
│   ├── location_service.dart   # GPS services
│   └── ...
├── utils/                       # Utility functions
│   ├── validators.dart
│   ├── formatters.dart
│   └── constants.dart
└── widgets/                     # Reusable widgets
    ├── custom_button.dart
    ├── loading_indicator.dart
    └── ...
```

### 2.2 File quan trọng

| File | Mô tả |
|------|-------|
| `lib/main.dart` | Entry point, khởi tạo Firebase, FCM, notification channel |
| `lib/globals.dart` | Biến global như `gIPAddress`, `gUserLogin`, `gFcmToken` |
| `pubspec.yaml` | Cấu hình dependencies, assets |
| `android/app/google-services.json` | Firebase config cho Android |
| `android/app/build.gradle.kts` | Build config Android |

---

## 3. Dependencies & Packages

### 3.1 Core Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.2
```

### 3.2 AI & Computer Vision

```yaml
  google_mlkit_face_detection: 0.10.0  # Nhận diện khuôn mặt
  camera: 0.10.5+6                      # Camera access
  image_picker: ^1.0.7                  # Pick images
  image: ^4.1.7                         # Image processing
```

**Mục đích:**
- `google_mlkit_face_detection`: Phát hiện khuôn mặt trên thiết bị (on-device ML)
- `camera`: Truy cập camera để chụp ảnh real-time
- `image_picker`: Chọn ảnh từ gallery/camera
- `image`: Xử lý, chuyển đổi định dạng ảnh

### 3.3 Location Services

```yaml
  geolocator: ^14.0.2      # GPS location
  geocoding: ^4.0.0        # Address ↔ Coordinates
```

**Mục đích:**
- Lấy tọa độ GPS khi check-in/check-out
- Chuyển đổi tọa độ thành địa chỉ đọc được

### 3.4 Networking & API

```yaml
  http: ^1.4.0  # HTTP client
```

**Mục đích:**
- Gọi REST API đến backend
- Upload ảnh, gửi/nhận dữ liệu JSON

### 3.5 Firebase Services

```yaml
  firebase_core: ^4.2.1              # Firebase SDK core
  firebase_messaging: ^16.0.4        # Push notifications
  flutter_local_notifications: ^19.5.0  # Local notifications
```

**Mục đích:**
- Firebase Cloud Messaging (FCM) cho push notifications
- Hiển thị notification với custom sound
- Background notification handling

### 3.6 UI & Media

```yaml
  cached_network_image: ^3.3.1  # Cache images từ network
  pdf: ^3.10.4                  # Tạo PDF documents
  printing: ^5.12.0             # In và xuất PDF
  audioplayers: ^6.5.1          # Phát âm thanh
  flutter_tts: ^4.2.3           # Text-to-speech
```

### 3.7 Utilities

```yaml
  path_provider: ^2.1.1    # Truy cập thư mục hệ thống
  path: ^1.8.3             # Thao tác với file paths
  permission_handler: ^12.0.1  # Quản lý permissions
  intl: ^0.20.2            # Internationalization, date formatting
```

### 3.8 Development

```yaml
dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0  # Linting rules
```

---

## 4. Kiến trúc ứng dụng

### 4.1 Pattern: Simple MVC-like

Ứng dụng sử dụng kiến trúc đơn giản:
- **Models** (`lib/models/`): Data classes
- **Views** (`lib/pages/`, `lib/widgets/`): UI components
- **Controllers/Services** (`lib/services/`): Business logic

**Không sử dụng:**
- Provider
- Bloc
- GetX
- Redux

### 4.2 Luồng dữ liệu

```
User Interaction → Page/Widget → Service → API → Backend
                                    ↓
                                 Update UI
```

### 4.3 State Management

**Phương pháp:** `StatefulWidget` + `setState()`

```dart
// Example
class HomePage extends StatefulWidget {
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool isLoading = false;
  
  void loadData() {
    setState(() {
      isLoading = true;
    });
    // ... fetch data
    setState(() {
      isLoading = false;
    });
  }
  
  @override
  Widget build(BuildContext context) {
    return isLoading ? CircularProgressIndicator() : Content();
  }
}
```

**Lưu ý:** Tránh refactor sang state management phức tạp nếu không cần thiết.

---

## 5. State Management

### 5.1 Global State (globals.dart)

File `lib/globals.dart` chứa các biến global được sử dụng xuyên suốt app:

```dart
// lib/globals.dart
String gIPAddress = "http://your-backend-ip:8000";
Map<String, dynamic> gUserLogin = {};  // User info sau khi login
String gFcmToken = "";  // FCM token
```

**Cách sử dụng:**

```dart
import 'globals.dart' as globals;

// Đọc
String apiUrl = globals.gIPAddress;
String userName = globals.gUserLogin['name'];

// Ghi
globals.gUserLogin = response['user'];
globals.gFcmToken = token;
```

### 5.2 Local State

Mỗi page/widget quản lý state riêng qua `StatefulWidget`:

```dart
class MyWidget extends StatefulWidget {
  @override
  _MyWidgetState createState() => _MyWidgetState();
}

class _MyWidgetState extends State<MyWidget> {
  bool _isLoading = false;
  List<dynamic> _data = [];
  
  @override
  void initState() {
    super.initState();
    _loadData();
  }
  
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    // ... fetch data
    setState(() {
      _data = fetchedData;
      _isLoading = false;
    });
  }
  
  @override
  Widget build(BuildContext context) {
    return _isLoading 
      ? CircularProgressIndicator() 
      : ListView(children: _data.map(...).toList());
  }
}
```

---

## 6. Routing & Navigation

### 6.1 MaterialApp Routes

Routing được định nghĩa trong `lib/main.dart`:

```dart
class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: LoginPage(),
      routes: {
        '/home': (context) => HomePage(),
        '/checkin': (context) => CheckinPage(),
        '/identification': (context) => IdentificationPage(),
        // ... more routes
      },
    );
  }
}
```

### 6.2 Navigation Examples

**Push to named route:**

```dart
Navigator.pushNamed(context, '/home');
```

**Push with arguments:**

```dart
Navigator.push(
  context,
  MaterialPageRoute(
    builder: (context) => EmployeeDetailPage(userId: 123),
  ),
);
```

**Pop (quay lại):**

```dart
Navigator.pop(context);
```

**Replace (thay thế route hiện tại):**

```dart
Navigator.pushReplacementNamed(context, '/home');
```

---

## 7. Các trang chính (Pages)

### 7.1 Login Flow

#### LoginPage (`lib/login_page/login_page.dart`)

**Chức năng:**
- Đăng nhập bằng email + password
- Chọn vai trò: Station, User, Admin
- Lưu thông tin user vào `globals.gUserLogin`
- Chuyển đến HomePage

**API:**
```
POST /login
Body: { "email": "...", "password": "...", "fcm_token": "..." }
Response: { "user": {...}, "token": "..." }
```

**Code mẫu:**

```dart
Future<void> _handleLogin() async {
  final response = await http.post(
    Uri.parse('${globals.gIPAddress}/login'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'email': emailController.text,
      'password': passwordController.text,
      'fcm_token': globals.gFcmToken,
    }),
  );
  
  if (response.statusCode == 200) {
    final data = jsonDecode(response.body);
    setState(() {
      globals.gUserLogin = data['user'];
    });
    Navigator.pushReplacementNamed(context, '/home');
  }
}
```

#### RegisterPage (`lib/login_page/register_page.dart`)

**Chức năng:**
- Đăng ký tài khoản mới
- Upload ảnh đại diện
- Xác thực email format

**API:**
```
POST /register
Body: { "email": "...", "password": "...", "name": "...", "image": "base64..." }
```

#### ChangePasswordPage (`lib/login_page/change_password_page.dart`)

**Chức năng:**
- Đổi mật khẩu
- Yêu cầu mật khẩu cũ

### 7.2 Home & Dashboard

#### HomePage (`lib/pages/home_page.dart`)

**Chức năng:**
- Hiển thị menu khác nhau theo vai trò (Station/User/Admin)
- **Station**: Check-in, Identification, Logs
- **User**: Check-in, My Logs, User Info, Violations
- **Admin**: Employee Management, All Logs, Config, Reports

**Structure:**

```dart
class HomePage extends StatefulWidget {
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _userRole = '';
  
  @override
  void initState() {
    super.initState();
    _userRole = globals.gUserLogin['role'] ?? 'user';
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Home')),
      body: _buildMenuForRole(),
    );
  }
  
  Widget _buildMenuForRole() {
    if (_userRole == 'station') {
      return _buildStationMenu();
    } else if (_userRole == 'admin') {
      return _buildAdminMenu();
    } else {
      return _buildUserMenu();
    }
  }
}
```

### 7.3 Check-in/Check-out

#### CheckinPage (`lib/pages/checkin_page.dart`)

**Chức năng:**
- Bật camera để chụp khuôn mặt
- Phát hiện khuôn mặt bằng ML Kit
- Lấy GPS location
- Gửi ảnh + GPS đến backend để nhận diện
- Text-to-speech feedback

**Flow:**
1. Mở camera preview
2. Phát hiện khuôn mặt (ML Kit)
3. Chụp ảnh khi phát hiện khuôn mặt
4. Lấy GPS coordinates
5. Gửi POST request đến `/recognize`
6. Hiển thị kết quả + TTS

**API:**
```
POST /recognize
Body: {
  "image": "base64...",
  "latitude": 10.12345,
  "longitude": 106.12345,
  "address": "123 Street, City"
}
Response: {
  "user": {...},
  "message": "Check-in successful",
  "type": "checkin"
}
```

**Code mẫu:**

```dart
Future<void> _captureAndRecognize() async {
  // 1. Capture image
  final XFile? photo = await _cameraController.takePicture();
  
  // 2. Get location
  Position position = await Geolocator.getCurrentPosition();
  
  // 3. Convert image to base64
  final bytes = await photo.readAsBytes();
  String base64Image = base64Encode(bytes);
  
  // 4. Send to API
  final response = await http.post(
    Uri.parse('${globals.gIPAddress}/recognize'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'image': base64Image,
      'latitude': position.latitude,
      'longitude': position.longitude,
    }),
  );
  
  // 5. Handle response
  if (response.statusCode == 200) {
    final data = jsonDecode(response.body);
    _speakResult(data['message']);
  }
}
```

#### IdentificationPage (`lib/pages/identification_page.dart`)

**Chức năng:**
- Dành cho Station
- Tương tự CheckinPage nhưng dùng API `/recognize_station`
- Không cần login, chỉ nhận diện khuôn mặt

### 7.4 Employee Management (Admin)

#### EmployeeListPage (`lib/pages/employee_list_page.dart`)

**Chức năng:**
- Hiển thị danh sách tất cả nhân viên
- Tìm kiếm nhân viên
- Xem chi tiết, chỉnh sửa, xóa
- Pagination support

**API:**
```
GET /users?page=1&limit=20&search=keyword
Response: {
  "users": [...],
  "total": 100,
  "page": 1,
  "limit": 20
}
```

#### AddUsersPage (`lib/pages/add_users_page.dart`)

**Chức năng:**
- Thêm nhân viên mới
- Upload ảnh khuôn mặt
- Chọn role, department
- Validation form

**API:**
```
POST /users
Body: {
  "name": "...",
  "email": "...",
  "role": "user",
  "image": "base64...",
  "department": "..."
}
```

### 7.5 Logs & Reports

#### LogsPage (`lib/pages/logs_page.dart`)

**Chức năng:**
- Hiển thị tất cả logs (check-in + check-out)
- Filter theo ngày, user
- Xuất PDF

**API:**
```
GET /logs?start_date=2026-01-01&end_date=2026-01-31&user_id=123
```

#### LogsinPage (`lib/pages/logsin_page.dart`)

- Chỉ logs check-in

#### LogsoutPage (`lib/pages/logsout_page.dart`)

- Chỉ logs check-out

### 7.6 User Info & Settings

#### UserinfoPage (`lib/pages/userinfo_page.dart`)

**Chức năng:**
- Xem/Cập nhật thông tin cá nhân
- Đổi avatar
- Xem thống kê chấm công cá nhân
- Xem violations

#### ConfigTimePage (`lib/pages/config_time_page.dart`)

**Chức năng (Admin):**
- Cấu hình giờ làm việc
- Grace period
- Monthly quota
- Auto-checkout time

---

## 8. Models & Data

### 8.1 User Model

```dart
// lib/models/user.dart
class User {
  final int id;
  final String name;
  final String email;
  final String role;
  final String? imageUrl;
  final String? department;
  
  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.imageUrl,
    this.department,
  });
  
  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      name: json['name'],
      email: json['email'],
      role: json['role'],
      imageUrl: json['image_url'],
      department: json['department'],
    );
  }
  
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'image_url': imageUrl,
      'department': department,
    };
  }
}
```

### 8.2 Attendance Model

```dart
// lib/models/attendance.dart
class Attendance {
  final int id;
  final int userId;
  final String userName;
  final String type; // 'checkin' or 'checkout'
  final DateTime timestamp;
  final double? latitude;
  final double? longitude;
  final String? address;
  
  Attendance({
    required this.id,
    required this.userId,
    required this.userName,
    required this.type,
    required this.timestamp,
    this.latitude,
    this.longitude,
    this.address,
  });
  
  factory Attendance.fromJson(Map<String, dynamic> json) {
    return Attendance(
      id: json['id'],
      userId: json['user_id'],
      userName: json['user_name'],
      type: json['type'],
      timestamp: DateTime.parse(json['timestamp']),
      latitude: json['latitude']?.toDouble(),
      longitude: json['longitude']?.toDouble(),
      address: json['address'],
    );
  }
}
```

### 8.3 Violation Model

```dart
// lib/models/violation.dart
class Violation {
  final int id;
  final int userId;
  final String userName;
  final String type; // 'late', 'early_leave', 'missing_checkout'
  final DateTime date;
  final String? description;
  final bool isExcused;
  
  Violation({
    required this.id,
    required this.userId,
    required this.userName,
    required this.type,
    required this.date,
    this.description,
    required this.isExcused,
  });
  
  factory Violation.fromJson(Map<String, dynamic> json) {
    return Violation(
      id: json['id'],
      userId: json['user_id'],
      userName: json['user_name'],
      type: json['type'],
      date: DateTime.parse(json['date']),
      description: json['description'],
      isExcused: json['is_excused'] ?? false,
    );
  }
}
```

---

## 9. Services

### 9.1 API Service

```dart
// lib/services/api_service.dart
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../globals.dart' as globals;

class ApiService {
  static String get baseUrl => globals.gIPAddress;
  
  // Login
  static Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'fcm_token': globals.gFcmToken,
      }),
    );
    
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Login failed');
    }
  }
  
  // Get users
  static Future<List<dynamic>> getUsers({int page = 1, int limit = 20}) async {
    final response = await http.get(
      Uri.parse('$baseUrl/users?page=$page&limit=$limit'),
    );
    
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['users'];
    } else {
      throw Exception('Failed to load users');
    }
  }
  
  // Face recognition
  static Future<Map<String, dynamic>> recognize({
    required String base64Image,
    required double latitude,
    required double longitude,
    String? address,
  }) async {
    final response = await http.post(
      Uri.parse('$baseUrl/recognize'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'image': base64Image,
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
      }),
    );
    
    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Recognition failed');
    }
  }
}
```

### 9.2 Location Service

```dart
// lib/services/location_service.dart
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class LocationService {
  // Get current position
  static Future<Position> getCurrentPosition() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled');
    }
    
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied');
      }
    }
    
    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }
  
  // Get address from coordinates
  static Future<String> getAddressFromCoordinates(
    double latitude,
    double longitude,
  ) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(
        latitude,
        longitude,
      );
      
      if (placemarks.isNotEmpty) {
        Placemark place = placemarks[0];
        return '${place.street}, ${place.locality}, ${place.country}';
      }
    } catch (e) {
      print('Error getting address: $e');
    }
    return 'Unknown location';
  }
}
```

---

## 10. API Integration

### 10.1 Backend Endpoints

**Base URL:** Cấu hình trong `globals.gIPAddress`

```dart
// lib/globals.dart
String gIPAddress = "http://192.168.1.100:8000";  // Change this!
```

### 10.2 Danh sách API

| Endpoint | Method | Description | Auth |
|----------|--------|-------------|------|
| `/login` | POST | Đăng nhập | No |
| `/register` | POST | Đăng ký | No |
| `/users` | GET | Danh sách users | Yes |
| `/users` | POST | Tạo user mới | Admin |
| `/users/{id}` | PUT | Cập nhật user | Admin |
| `/users/{id}` | DELETE | Xóa user | Admin |
| `/recognize` | POST | Nhận diện khuôn mặt (User) | No |
| `/recognize_station` | POST | Nhận diện (Station) | No |
| `/logs` | GET | Lấy logs chấm công | Yes |
| `/violations` | GET | Lấy violations | Yes |
| `/config` | GET | Lấy cấu hình | Admin |
| `/config` | PUT | Cập nhật cấu hình | Admin |

### 10.3 Request/Response Examples

**Login:**

```dart
// Request
POST /login
Content-Type: application/json

{
  "email": "user@example.com",
  "password": "password123",
  "fcm_token": "fcm_token_here"
}

// Response (Success)
{
  "user": {
    "id": 1,
    "name": "John Doe",
    "email": "user@example.com",
    "role": "user",
    "image_url": "http://..."
  },
  "token": "jwt_token_here"
}
```

**Recognize Face:**

```dart
// Request
POST /recognize
Content-Type: application/json

{
  "image": "data:image/jpeg;base64,/9j/4AAQ...",
  "latitude": 10.7756,
  "longitude": 106.7019,
  "address": "123 Street, HCMC"
}

// Response
{
  "user": {
    "id": 1,
    "name": "John Doe"
  },
  "message": "Check-in thành công lúc 08:30",
  "type": "checkin",
  "timestamp": "2026-01-21T08:30:00Z"
}
```

### 10.4 Error Handling

```dart
Future<void> apiCall() async {
  try {
    final response = await http.get(Uri.parse('$baseUrl/endpoint'));
    
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      // Handle success
    } else if (response.statusCode == 401) {
      // Unauthorized - redirect to login
      Navigator.pushReplacementNamed(context, '/login');
    } else if (response.statusCode == 404) {
      // Not found
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Error'),
          content: Text('Resource not found'),
        ),
      );
    } else {
      // Other errors
      throw Exception('API Error: ${response.statusCode}');
    }
  } catch (e) {
    print('Network error: $e');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Network Error'),
        content: Text('Please check your connection'),
      ),
    );
  }
}
```

---

## 11. Firebase & Push Notifications

### 11.1 Firebase Setup

**Files:**
- `android/app/google-services.json` - Firebase config for Android
- `ios/Runner/GoogleService-Info.plist` - Firebase config for iOS

### 11.2 FCM Service

```dart
// lib/main.dart - FCM initialization
class FCMService {
  static Future<void> initFCM() async {
    // Request permission (iOS)
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    
    // Get FCM token
    String? token = await FirebaseMessaging.instance.getToken();
    if (token != null) {
      globals.gFcmToken = token;
      print('FCM Token: $token');
    }
    
    // Listen to token refresh
    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      globals.gFcmToken = newToken;
    });
    
    // Foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _showNotification(message);
    });
    
    // Background messages
    FirebaseMessaging.onBackgroundMessage(
      _firebaseMessagingBackgroundHandler,
    );
  }
  
  static void _showNotification(RemoteMessage message) {
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;
    
    if (notification != null && android != null) {
      flutterLocalNotificationsPlugin.show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'face_channel_04',
            'Face Notifications',
            channelDescription: 'Channel with custom sound',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            sound: RawResourceAndroidNotificationSound('ring'),
          ),
        ),
      );
    }
  }
}
```

### 11.3 Custom Notification Sound

**Android:**

1. Đặt file âm thanh trong `android/app/src/main/res/raw/ring.mp3`
2. Sử dụng trong code:

```dart
sound: RawResourceAndroidNotificationSound('ring'),
```

**iOS:**
- Đặt trong `ios/Runner/` và cấu hình trong Info.plist

### 11.4 Notification Types

```dart
// Violation notification
{
  "notification": {
    "title": "Vi phạm chấm công",
    "body": "Bạn đã đi muộn hôm nay"
  },
  "data": {
    "type": "violation",
    "violation_id": "123"
  }
}

// General notification
{
  "notification": {
    "title": "Thông báo",
    "body": "Nhớ check-out trước 18:00"
  }
}
```

---

## 12. Camera & Face Detection

### 12.1 Camera Setup

```dart
import 'package:camera/camera.dart';

class CameraPage extends StatefulWidget {
  @override
  _CameraPageState createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraController? _cameraController;
  List<CameraDescription>? cameras;
  
  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }
  
  Future<void> _initializeCamera() async {
    cameras = await availableCameras();
    _cameraController = CameraController(
      cameras![1],  // Front camera
      ResolutionPreset.high,
    );
    
    await _cameraController!.initialize();
    setState(() {});
  }
  
  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return Center(child: CircularProgressIndicator());
    }
    
    return CameraPreview(_cameraController!);
  }
}
```

### 12.2 Face Detection with ML Kit

```dart
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

class FaceDetector {
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: true,
      enableClassification: true,
    ),
  );
  
  Future<List<Face>> detectFaces(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final faces = await _faceDetector.processImage(inputImage);
    return faces;
  }
  
  Future<bool> hasFace(String imagePath) async {
    final faces = await detectFaces(imagePath);
    return faces.isNotEmpty;
  }
  
  void dispose() {
    _faceDetector.close();
  }
}
```

### 12.3 Capture & Process Flow

```dart
Future<void> captureAndRecognize() async {
  // 1. Take picture
  final XFile photo = await _cameraController!.takePicture();
  
  // 2. Detect face
  final faceDetector = FaceDetector();
  bool hasFace = await faceDetector.hasFace(photo.path);
  
  if (!hasFace) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Không phát hiện khuôn mặt'),
        content: Text('Vui lòng đặt mặt vào khung hình'),
      ),
    );
    return;
  }
  
  // 3. Convert to base64
  final bytes = await photo.readAsBytes();
  String base64Image = base64Encode(bytes);
  
  // 4. Get location
  Position position = await LocationService.getCurrentPosition();
  String address = await LocationService.getAddressFromCoordinates(
    position.latitude,
    position.longitude,
  );
  
  // 5. Send to API
  final result = await ApiService.recognize(
    base64Image: base64Image,
    latitude: position.latitude,
    longitude: position.longitude,
    address: address,
  );
  
  // 6. Show result
  _showResult(result);
  
  // 7. Cleanup
  faceDetector.dispose();
}
```

---

## 13. GPS & Location Services

### 13.1 Permission Request

```dart
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

Future<bool> requestLocationPermission() async {
  var status = await Permission.location.status;
  
  if (status.isDenied) {
    status = await Permission.location.request();
  }
  
  return status.isGranted;
}
```

### 13.2 Get Current Location

```dart
Future<Position?> getCurrentLocation() async {
  bool hasPermission = await requestLocationPermission();
  
  if (!hasPermission) {
    print('Location permission denied');
    return null;
  }
  
  bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
  if (!serviceEnabled) {
    print('Location service disabled');
    return null;
  }
  
  return await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
}
```

### 13.3 Geocoding (Coordinates ↔ Address)

```dart
import 'package:geocoding/geocoding.dart';

// Coordinates to Address
Future<String> getAddressFromLatLng(double lat, double lng) async {
  try {
    List<Placemark> placemarks = await placemarkFromCoordinates(lat, lng);
    
    if (placemarks.isNotEmpty) {
      Placemark place = placemarks[0];
      return '${place.street}, ${place.subLocality}, ${place.locality}, ${place.country}';
    }
  } catch (e) {
    print('Geocoding error: $e');
  }
  return 'Unknown location';
}

// Address to Coordinates
Future<Location?> getLatLngFromAddress(String address) async {
  try {
    List<Location> locations = await locationFromAddress(address);
    return locations.isNotEmpty ? locations[0] : null;
  } catch (e) {
    print('Geocoding error: $e');
    return null;
  }
}
```

---

## 14. Permissions

### 14.1 AndroidManifest.xml

```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<manifest>
  <uses-permission android:name="android.permission.INTERNET" />
  <uses-permission android:name="android.permission.CAMERA" />
  <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
  <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
  <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" />
  <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
  
  <application>
    ...
  </application>
</manifest>
```

### 14.2 iOS Info.plist

```xml
<!-- ios/Runner/Info.plist -->
<dict>
  <key>NSCameraUsageDescription</key>
  <string>We need camera access for face recognition</string>
  
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>We need location for attendance tracking</string>
  
  <key>NSPhotoLibraryUsageDescription</key>
  <string>We need photo library access to select images</string>
</dict>
```

### 14.3 Runtime Permission Requests

```dart
import 'package:permission_handler/permission_handler.dart';

Future<void> requestAllPermissions() async {
  Map<Permission, PermissionStatus> statuses = await [
    Permission.camera,
    Permission.location,
    Permission.storage,
  ].request();
  
  statuses.forEach((permission, status) {
    print('$permission: $status');
  });
}
```

---

## 15. Assets & Resources

### 15.1 Assets Configuration (pubspec.yaml)

```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/fonts/Roboto-Regular.ttf
    - assets/beep-08b.wav
    - assets/logo1.png
    - assets/logo2.png
```

### 15.2 Using Assets

**Images:**

```dart
// Local asset
Image.asset('assets/logo1.png', width: 100, height: 100)

// Network image with cache
CachedNetworkImage(
  imageUrl: 'http://example.com/image.jpg',
  placeholder: (context, url) => CircularProgressIndicator(),
  errorWidget: (context, url, error) => Icon(Icons.error),
)
```

**Audio:**

```dart
import 'package:audioplayers/audioplayers.dart';

final player = AudioPlayer();
await player.play(AssetSource('beep-08b.wav'));
```

**Fonts:**

```yaml
flutter:
  fonts:
    - family: Roboto
      fonts:
        - asset: assets/fonts/Roboto-Regular.ttf
```

```dart
Text(
  'Hello',
  style: TextStyle(fontFamily: 'Roboto'),
)
```

---

## 16. Hướng dẫn Setup

### 16.1 Prerequisites

- Flutter SDK ^3.8.1
- Dart SDK ^3.8.1
- Android Studio / VS Code
- Android SDK (API 21+)
- Xcode (cho iOS, chỉ trên macOS)

### 16.2 Installation Steps

```bash
# 1. Clone repository
git clone <repo-url>
cd FaceAttendanceApp_10_14_Tablet

# 2. Install dependencies
flutter pub get

# 3. Cấu hình backend IP
# Edit lib/globals.dart
# String gIPAddress = "http://YOUR_BACKEND_IP:8000";

# 4. Setup Firebase
# - Đặt google-services.json vào android/app/
# - Đặt GoogleService-Info.plist vào ios/Runner/

# 5. Run on device/emulator
flutter run

# 6. Build release
flutter build apk --release          # Android APK
flutter build appbundle --release    # Android App Bundle
flutter build ios --release          # iOS (requires macOS)
```

### 16.3 Configuration

**Backend URL:**

```dart
// lib/globals.dart
String gIPAddress = "http://192.168.1.100:8000";  // Local development
// String gIPAddress = "https://api.yourserver.com";  // Production
```

**Firebase:**

1. Tạo project trên [Firebase Console](https://console.firebase.google.com)
2. Download `google-services.json` (Android)
3. Download `GoogleService-Info.plist` (iOS)
4. Đặt vào thư mục tương ứng

### 16.4 Running on Physical Device

**Android:**

```bash
# Enable USB debugging on device
# Settings > Developer Options > USB Debugging

# Connect device via USB
flutter devices

# Run
flutter run
```

**iOS:**

```bash
# Requires macOS, Xcode, Apple Developer Account

# Open iOS project
open ios/Runner.xcworkspace

# Configure signing in Xcode
# Build > Run
```

---

## 17. Build & Deployment

### 17.1 Android Build

**Debug APK:**

```bash
flutter build apk --debug
# Output: build/app/outputs/flutter-apk/app-debug.apk
```

**Release APK:**

```bash
flutter build apk --release
# Output: build/app/outputs/flutter-apk/app-release.apk
```

**App Bundle (Google Play):**

```bash
flutter build appbundle --release
# Output: build/app/outputs/bundle/release/app-release.aab
```

**With Obfuscation:**

```bash
flutter build appbundle --release \
  --obfuscate \
  --split-debug-info=build/debug
```

### 17.2 Code Signing (Android)

**Create keystore:**

```bash
keytool -genkey -v -keystore release-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias release
```

**Configure `android/key.properties`:**

```properties
storePassword=<password>
keyPassword=<password>
keyAlias=release
storeFile=<path-to-keystore>/release-keystore.jks
```

### 17.3 iOS Build

```bash
# Development build
flutter build ios --debug

# Release build
flutter build ios --release

# Archive for App Store (in Xcode)
# Product > Archive
```

### 17.4 Version Management

**Update version in `pubspec.yaml`:**

```yaml
version: 1.0.0+1  # version+buildNumber
```

**Auto-increment:**

```bash
# Increment build number
flutter build apk --release --build-number=2

# Or update pubspec.yaml manually
version: 1.0.1+2
```

---

## 18. Best Practices

### 18.1 Code Organization

✅ **DO:**
- Tách UI và business logic
- Tạo reusable widgets
- Sử dụng constants cho values lặp lại
- Comment code phức tạp

❌ **DON'T:**
- Hardcode API URLs trong nhiều files
- Duplicate code
- Ignore errors
- Commit sensitive data (API keys, passwords)

### 18.2 State Management

✅ **DO:**
- Sử dụng `StatefulWidget` cho local state
- Dùng global variables (`globals.dart`) cho shared state
- Gọi `setState()` khi update UI

❌ **DON'T:**
- Refactor sang Provider/Bloc khi không cần thiết
- Overuse global variables
- Forget to dispose controllers

### 18.3 API Calls

✅ **DO:**
- Sử dụng async/await
- Handle errors với try-catch
- Show loading indicators
- Validate responses

```dart
Future<void> fetchData() async {
  setState(() => isLoading = true);
  
  try {
    final response = await ApiService.getData();
    setState(() {
      data = response;
      isLoading = false;
    });
  } catch (e) {
    setState(() => isLoading = false);
    showErrorDialog(e.toString());
  }
}
```

### 18.4 Performance

✅ **DO:**
- Dispose controllers (`CameraController`, `TextEditingController`)
- Use `const` constructors when possible
- Cache network images
- Lazy load lists (pagination)

```dart
@override
void dispose() {
  _cameraController?.dispose();
  _emailController.dispose();
  super.dispose();
}
```

### 18.5 Security

✅ **DO:**
- Validate user input
- Use HTTPS for production
- Store sensitive data securely
- Implement authentication

❌ **DON'T:**
- Store passwords in plain text
- Expose API keys in code
- Skip input validation

### 18.6 UI/UX

✅ **DO:**
- Show loading states
- Provide error feedback
- Use consistent styling
- Support both orientations

```dart
// Loading indicator
if (isLoading)
  Center(child: CircularProgressIndicator())
else
  ContentWidget()
```

---

## 19. Troubleshooting

### 19.1 Common Issues

#### Build Errors

**Problem:** `Could not resolve all files for configuration`

**Solution:**
```bash
flutter clean
flutter pub get
flutter build apk
```

#### Camera Issues

**Problem:** Camera không khởi tạo

**Solution:**
- Kiểm tra permissions trong AndroidManifest.xml
- Request runtime permission
- Test trên physical device (emulator có thể không hỗ trợ)

```dart
// Request camera permission
await Permission.camera.request();
```

#### GPS Issues

**Problem:** Không lấy được location

**Solution:**
- Enable Location Services trên device
- Request location permission
- Check `AndroidManifest.xml` có permissions

```dart
bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
if (!serviceEnabled) {
  // Prompt user to enable
}
```

#### Firebase Issues

**Problem:** FCM không nhận notification

**Solution:**
- Kiểm tra `google-services.json` đúng project
- Test trên physical device
- Check notification permissions
- Verify Firebase console settings

### 19.2 Debug Tools

**Flutter Inspector:**

```bash
# Run with debug mode
flutter run --debug

# Open DevTools
flutter pub global activate devtools
flutter pub global run devtools
```

**Logging:**

```dart
import 'dart:developer' as developer;

developer.log('Message', name: 'my.app');
print('Debug: $variable');
```

**Network Debugging:**

```bash
# Charles Proxy / Postman
# Intercept HTTP requests
```

### 19.3 Performance Profiling

```bash
# Profile mode
flutter run --profile

# Performance overlay
flutter run --profile --trace-skia
```

### 19.4 Testing

**Widget Tests:**

```dart
// test/widget_test.dart
testWidgets('Login button test', (WidgetTester tester) async {
  await tester.pumpWidget(MyApp());
  
  expect(find.text('Login'), findsOneWidget);
  
  await tester.tap(find.byType(ElevatedButton));
  await tester.pump();
});
```

**Run tests:**

```bash
flutter test
```

---

## Phụ lục A: Dependency Reference

| Package | Version | Purpose |
|---------|---------|---------|
| `google_mlkit_face_detection` | 0.10.0 | ML Kit face detection |
| `camera` | 0.10.5+6 | Camera access |
| `geolocator` | ^14.0.2 | GPS location |
| `geocoding` | ^4.0.0 | Address conversion |
| `http` | ^1.4.0 | HTTP client |
| `firebase_core` | ^4.2.1 | Firebase SDK |
| `firebase_messaging` | ^16.0.4 | FCM push notifications |
| `flutter_local_notifications` | ^19.5.0 | Local notifications |
| `image_picker` | ^1.0.7 | Pick images |
| `permission_handler` | ^12.0.1 | Runtime permissions |
| `cached_network_image` | ^3.3.1 | Image caching |
| `pdf` | ^3.10.4 | PDF generation |
| `printing` | ^5.12.0 | PDF printing |
| `audioplayers` | ^6.5.1 | Audio playback |
| `flutter_tts` | ^4.2.3 | Text-to-speech |
| `intl` | ^0.20.2 | Internationalization |

---

## Phụ lục B: Key Files Quick Reference

```
lib/
├── main.dart                    # App entry, Firebase init
├── globals.dart                 # Global variables (IP, user, FCM)
│
├── login_page/
│   ├── login_page.dart         # Login screen
│   └── register_page.dart      # Registration
│
├── pages/
│   ├── home_page.dart          # Main dashboard
│   ├── checkin_page.dart       # Face recognition check-in
│   ├── identification_page.dart # Station mode recognition
│   ├── employee_list_page.dart # Employee management
│   └── userinfo_page.dart      # User profile
│
├── models/
│   ├── user.dart               # User data model
│   ├── attendance.dart         # Attendance record
│   └── violation.dart          # Violation record
│
└── services/
    ├── api_service.dart        # HTTP API calls
    ├── fcm_service.dart        # Firebase messaging
    └── location_service.dart   # GPS services
```

---

## Kết luận

Tài liệu này cung cấp hướng dẫn toàn diện cho Flutter frontend của Face Attendance App. Để biết thêm chi tiết về backend API, xem `README.md` và `ARCHITECTURE.md`.

**Liên hệ & Hỗ trợ:**
- Issues: [GitHub Issues]
- Documentation: [Project Wiki]

**Version History:**
- v1.0.0 (21/01/2026): Initial comprehensive documentation

---

*Tài liệu này được tạo và duy trì cho team phát triển Face Attendance App.*
