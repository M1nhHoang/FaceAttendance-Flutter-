# Phát hành bản cập nhật lên App Store

Quy trình đầy đủ để build và đẩy một bản cập nhật của **Face Attendance** lên App Store.

## Thông số cố định

| Mục | Giá trị |
|---|---|
| Bundle ID (iOS) | `ai.azvision.attendance` |
| Bundle ID (Android) | `ai.azvision.faceattendance` — **khác iOS, đừng nhầm** |
| App Store ID | `6759900650` |
| Tài khoản Apple | AZVISION TECHNOLOGY JOINT STOCK COMPANY (Organization) |
| Firebase project | `faceattendance-9fe8d` (số hiệu `41472570894`) |
| iOS tối thiểu | 16.0 |

Bundle ID hai nền tảng khác nhau một chữ `face`. Build nhầm thì Apple coi là app khác và
từ chối, nên kiểm tra lại mỗi lần trước khi archive.

---

## Bước 1 — Cài phần mềm trên máy Mac

Mở **Terminal** (`Cmd` + `Space`, gõ "terminal"):

```bash
xcode-select --install

# Homebrew, nếu chưa có
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

brew install cocoapods
brew install --cask flutter

flutter doctor
```

Cài **Xcode** từ App Store (khoảng 10 GB). Cài xong phải mở Xcode lên một lần để nó tải nốt
các component đi kèm.

`flutter doctor` phải báo ✓ ở dòng Xcode. Nếu vướng license thì chạy
`sudo xcodebuild -license accept`.

## Bước 2 — Lấy code về

```bash
cd ~
git clone https://github.com/AZVision-Tech/FaceAttendance-Flutter.git
cd FaceAttendance-Flutter
```

Repo private nên GitHub sẽ hỏi đăng nhập. Chỗ password phải dán **Personal Access Token**,
không phải mật khẩu tài khoản — tạo tại https://github.com/settings/tokens (Generate new
token classic, tick quyền `repo`).

## Bước 3 — Lấy Team ID

1. https://developer.apple.com/account
2. Cột trái → **Membership details**
3. Chép lại **Team ID** (10 ký tự)

## Bước 4 — Tạo khóa APNs

Bước này chỉ làm một lần cho cả vòng đời app. Nếu Firebase đã có khóa APNs rồi thì bỏ qua.

1. https://developer.apple.com/account/resources/authkeys/list
2. Bấm **+**
3. Key Name: `FaceAttendance APNs`
4. Tick **Apple Push Notifications service (APNs)** → **Continue** → **Register**
5. Chép lại **Key ID** hiện ra ở trang kế tiếp
6. **Download** → được file `AuthKey_XXXXXXXXXX.p8`

> ⚠️ File `.p8` **chỉ tải được đúng một lần**. Cất ngay vào `AZVision-keys` cùng chỗ với
> keystore Android. Mất thì phải thu hồi và tạo khóa mới.

## Bước 5 — Đăng ký app iOS trên Firebase

1. https://console.firebase.google.com → project **faceattendance-9fe8d**
2. Biểu tượng **⚙️** cạnh "Project Overview" → **Project settings**
3. Cuộn xuống **Your apps** → bấm nút **iOS+**
4. Điền:
   - Apple bundle ID: `ai.azvision.attendance`
   - App nickname: `Face Attendance iOS`
   - App Store ID: `6759900650`
5. **Register app** → **Download GoogleService-Info.plist**
6. Các bước hướng dẫn SDK tiếp theo của Firebase: **bỏ qua**, bấm Next cho đến hết. Flutter
   tự lo phần đó.

Rồi nạp khóa APNs vào Firebase, vẫn trong **Project settings**:

1. Tab **Cloud Messaging**
2. Mục **Apple app configuration** → **APNs Authentication Key** → **Upload**
3. Chọn file `.p8`, điền **Key ID** (bước 4) và **Team ID** (bước 3)

## Bước 6 — Nạp GoogleService-Info.plist vào Xcode

Đây là bước sai nhiều nhất. **Copy file vào thư mục là chưa đủ** — file phải là thành viên
của target Runner, nếu không nó không nằm trong bundle và app crash ngay khi mở.

```bash
cd ~/FaceAttendance-Flutter
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

> Mở `Runner.xcworkspace`, **không phải** `Runner.xcodeproj`. Mở nhầm thì Xcode báo thiếu
> thư viện hàng loạt (`Module 'firebase_core' not found`).

`pod install` lần đầu tải vài trăm MB (Firebase + ML Kit), mất 10–15 phút.

Trong Xcode:

1. Cột trái, chuột phải vào thư mục **Runner** (thư mục chứa `AppDelegate.swift`,
   `Info.plist`) → **Add Files to "Runner"...**
2. Chọn file `GoogleService-Info.plist` vừa tải
3. Ở phần dưới hộp thoại, bắt buộc:
   - ✅ **Copy items if needed**
   - Added folders: **Create groups**
   - Add to targets: ✅ **Runner**
4. **Add**

**Kiểm tra:** bấm **Runner** (dòng trên cùng, icon xanh) → tab **Build Phases** → mục
**Copy Bundle Resources** phải có `GoogleService-Info.plist`.

`.gitignore` gốc đã ghi `# KEPT: ios/Runner/GoogleService-Info.plist`, nghĩa là file này
được commit có chủ ý. Nhớ commit nó.

## Bước 7 — Ký và bật capability

1. Xcode → **Settings** → tab **Accounts** → **+** → **Apple ID** → đăng nhập tài khoản
   developer
2. Bấm **Runner** (dòng trên cùng cột trái) → target **Runner** → tab
   **Signing & Capabilities**
3. ✅ **Automatically manage signing**
4. **Team**: AZVISION TECHNOLOGY JOINT STOCK COMPANY
5. Xác nhận **Bundle Identifier** là `ai.azvision.attendance`
6. **+ Capability** → **Push Notifications**
7. **+ Capability** → **Background Modes** → tick **Remote notifications**

Hai capability này phải để Xcode tự thêm, vì nó sinh file entitlements và sửa project file.

## Bước 8 — Đối chiếu build number

`pubspec.yaml` dùng chung một build number cho cả hai store, nên phải vượt cả hai.

1. https://appstoreconnect.apple.com → **My Apps** → **Face Attendance**
2. Tab **TestFlight** → xem cột **Build**, lấy số lớn nhất
3. Đối chiếu với `version:` trong `pubspec.yaml` — phần sau dấu `+` phải lớn hơn số đó

Làm tương tự với versionCode bên Play Console nếu định phát hành cả Android.

## Bước 9 — Build và upload

```bash
cd ~/FaceAttendance-Flutter
flutter clean
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release

open build/ios/archive/Runner.xcarchive
```

Cửa sổ **Organizer** mở ra:

1. **Distribute App**
2. **App Store Connect** → Next
3. **Upload** → Next
4. Các trang sau để mặc định → Next
5. **Upload**

Upload xong Apple còn xử lý thêm 10–30 phút mới thấy build trong App Store Connect.

## Bước 10 — Gửi duyệt

https://appstoreconnect.apple.com → **My Apps** → **Face Attendance**

1. Cột trái, mục **iOS App** → **+ VERSION OR PLATFORM** → **iOS** → nhập số phiên bản mới
2. **What's New in This Version**: mô tả thay đổi bằng tiếng Việt
3. Mục **Build** → **+** → chọn build vừa upload
4. Mục **App Review Information**:
   - ✅ **Sign-In Required**
   - Điền một tài khoản nhân viên thật để reviewer đăng nhập được
   - Notes: `The app connects to the company's on-premise attendance server. Please use the provided account to sign in.`
5. **Save** → **Add for Review** → **Submit to App Review**

Thường duyệt trong 24–48 giờ.

---

## Những chỗ hay hỏng

| Triệu chứng | Nguyên nhân | Cách xử lý |
|---|---|---|
| `Module 'firebase_core' not found` | Mở `.xcodeproj` thay vì `.xcworkspace` | Đóng, mở lại `Runner.xcworkspace` |
| App crash ngay khi mở | `GoogleService-Info.plist` không thuộc target Runner | Làm lại bước 6, kiểm tra Copy Bundle Resources |
| `No profiles for 'ai.azvision.attendance' were found` | Chưa chọn Team | Làm lại bước 7 |
| `pod install` lỗi CDN | Cache CocoaPods cũ | `pod repo update` rồi chạy lại |
| `The bundle version must be higher` | Build number không vượt bản đã có | Sửa `pubspec.yaml`, build lại |
| Không nhận diện được mặt khi test | ML Kit không chạy trên simulator | Cắm iPhone thật vào và chọn máy đó |

**Reviewer của Apple ngồi ở nước ngoài** và sẽ gọi thẳng vào VPS production. Nếu firewall
chặn IP ngoài Việt Nam thì họ dừng ở màn hình đăng nhập và từ chối, với lý do chung chung
là app không hoạt động. Kiểm tra điều này trước khi submit.

---

## Nợ kỹ thuật cần trả

`Info.plist` đang mở `NSAllowsArbitraryLoads` vì server production trả lời trên IP trần
`171.244.41.218` không có chứng chỉ. Ngoại lệ phải mở toàn cục, do `NSExceptionDomains`
không nhận IP literal. Cái giá: mật khẩu, session token và ảnh khuôn mặt của nhân viên đi
qua mạng ở dạng không mã hóa — đúng lỗ hổng mà
`android/app/src/main/res/xml/network_security_config.xml` đã ghi lại.

Khi server có TLS, cần làm ba việc: xóa khối `NSAppTransportSecurity` trong `Info.plist`,
trỏ `AppConfig` sang `https://`, và xóa hẳn file network security config bên Android. Phần
`ServerConfig.compose()` đã xử lý sẵn tiền tố `https://` và cổng mặc định 443, nên không
phải sửa logic.
