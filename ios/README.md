# Phát hành bản cập nhật lên App Store

Quy trình đầy đủ để build và đẩy một bản cập nhật của **Face Attendance** lên App Store.

> **⚠️ Đọc trước: hiện công ty không có máy Mac build được**
>
> Máy Mac duy nhất là **MacBook Pro 15" 2017**, dừng ở macOS Ventura nên cao nhất chỉ cài
> được Xcode 15.2. App Store đòi Xcode 26 từ 28/04/2026, và đã đòi Xcode 16 từ 24/04/2025 —
> tức là máy đó **chưa bao giờ** build được app này. Bản 1.0.2 do lập trình viên cũ build
> trên máy riêng của họ, máy đó đã đi cùng người.
>
> **Đường phát hành hiện tại là [`codemagic.yaml`](../codemagic.yaml) ở thư mục gốc** — build
> trên máy Mac đám mây, không cần máy Mac nào của công ty. Xem hướng dẫn thiết lập ở cuối
> file đó và trong lịch sử commit của nhánh `ci/FAA-codemagic-ios-build`.
>
> Các bước dưới đây vẫn đúng và vẫn giữ lại, dành cho ngày công ty có một máy Mac đủ điều
> kiện (Sequoia 15.6 trở lên). Chúng cũng là tài liệu cho những gì `codemagic.yaml` đang tự
> động hoá.

## Thông số cố định

| Mục | Giá trị |
|---|---|
| Bundle ID (iOS) | `ai.azvision.attendance` |
| Bundle ID (Android) | `ai.azvision.faceattendance` — **khác iOS, đừng nhầm** |
| App Store ID | `6759900650` |
| Tài khoản Apple | AZVISION TECHNOLOGY JOINT STOCK COMPANY (Organization) |
| Firebase project | `faceattendance-9fe8d` (số hiệu `41472570894`) |
| iOS tối thiểu (deployment target) | 16.0 |
| macOS để build | **Sequoia 15.6** trở lên |
| Xcode để build | **26.3** — bắt buộc từ 28/04/2026, xem bước 1 |

Bundle ID hai nền tảng khác nhau một chữ `face`. Build nhầm thì Apple coi là app khác và
từ chối, nên kiểm tra lại mỗi lần trước khi archive.

---

## Bước 1 — Phiên bản macOS và Xcode

Đây là chỗ phải làm đúng trước tiên, vì nó quyết định máy có nộp được lên store hay không.

Từ **28/04/2026**, App Store chỉ nhận file build bằng **Xcode 26 trở lên với SDK iOS 26
trở lên**. Apple chặn ngay ở khâu upload, không phải khâu duyệt — nên build sai phiên bản là
mất trắng công archive.

Cặp phiên bản dùng cho dự án này:

| | |
|---|---|
| macOS | **Sequoia 15.6** trở lên |
| Xcode | **26.3** |

Xcode 26.3 là bản Xcode cuối cùng còn chạy trên Sequoia; từ 26.4 trở đi bắt buộc macOS Tahoe
26.2. Sequoia hỗ trợ nhiều máy Mac hơn Tahoe đáng kể, nên đây là mức thấp nhất mà vẫn nộp
được. Xcode 26.3 mang SDK iOS 26.2, thỏa yêu cầu của Apple.

Kiểm tra máy:  → **About This Mac**. Sequoia cần MacBook Air 2020+, MacBook Pro 2018+,
iMac 2019+, Mac mini 2018+, Mac Studio, hoặc Mac Pro 2019+. Máy cũ hơn thì không build
App Store được nữa và phải dùng dịch vụ build đám mây như Codemagic.

> **Đừng cài Xcode từ App Store.** App Store luôn đưa bản mới nhất, và bản mới nhất đòi
> macOS mới hơn Sequoia — cài xong mới phát hiện máy không chạy được. Tải đúng phiên bản tại
> https://developer.apple.com/download/all/ → tìm "Xcode 26.3" → tải file `.xip` (~10–15 GB)
> → giải nén → kéo vào thư mục Applications.

Lưu ý về **deployment target**: yêu cầu của Apple là *build bằng* SDK iOS 26, không phải
*chỉ chạy trên* iOS 26. `IPHONEOS_DEPLOYMENT_TARGET = 16.0` giữ nguyên, iPhone chạy iOS 16
vẫn cài được app.

Nâng cấp macOS: **System Settings** → **General** → **Software Update**. Miễn phí.

Cài nốt phần còn lại, mở **Terminal** (`Cmd` + `Space`, gõ "terminal"):

```bash
xcode-select --install

# Homebrew, nếu chưa có
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

brew install cocoapods
brew install --cask flutter

flutter doctor
```

Mở Xcode lên một lần sau khi cài để nó tải nốt các component đi kèm.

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

## Bước 4 — Firebase: đã làm sẵn, không phải làm gì

`ios/Runner/GoogleService-Info.plist` **đã nằm trong repo**, `git pull` là có. Nó được lấy
từ project **`faceattendance-9fe8d`** — đúng project mà server gửi push qua, chứ không phải
`attendance-dee0e` mà console mở ra mặc định. Không tải file khác đè lên.

Kiểm tra nhanh nếu cần: `BUNDLE_ID` = `ai.azvision.attendance`, `PROJECT_ID` =
`faceattendance-9fe8d`.

> **Push trên iOS hiện chưa chạy, và đó là chuyện đã biết.** Bật được nó cần nạp khóa APNs
> `.p8` vào Firebase console, mà không tài khoản nào của công ty có quyền vào console của
> `faceattendance-9fe8d` — chủ sở hữu duy nhất là Gmail cá nhân của lập trình viên đã nghỉ,
> và project không thuộc tổ chức nào cũng không gắn tài khoản thanh toán, nên Google không
> có đường khôi phục.
>
> Việc này **không chặn phát hành**. App vẫn build, cài, chấm công, xuất báo cáo bình thường
> — mọi thứ đó đi thẳng vào VPS của công ty. Push trên Android cũng không ảnh hưởng. Khi nào
> giải quyết xong phần sở hữu Firebase thì chỉ cần thay file plist rồi phát hành bản mới,
> không phải sửa dòng code nào: các đường iOS trong `FCMService.initFCM` đã nối sẵn.

## Bước 5 — Đưa GoogleService-Info.plist vào target Xcode

File đã có trong thư mục, nhưng **nằm trong thư mục là chưa đủ** — nó phải là thành viên của
target Runner, nếu không nó không được đóng gói vào app.

Không có nó thì `Firebase.initializeApp()` thất bại. App vẫn mở được (phần push đã được bọc
lại từ commit `5df3bb4`), nhưng sẽ không bao giờ nhận được thông báo, kể cả sau khi khóa
APNs được nạp.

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
2. Trỏ tới `ios/Runner/GoogleService-Info.plist` **ngay trong thư mục repo** — không phải
   file nào trong `Downloads`
3. Ở phần dưới hộp thoại:
   - ❌ **Bỏ tick** "Copy items if needed" — file đã nằm đúng chỗ rồi, tick vào là Xcode
     nhân đôi nó ra một bản lạc chỗ
   - Added folders: **Create groups**
   - Add to targets: ✅ **Runner** ← đây mới là ô quan trọng
4. **Add**

**Kiểm tra:** bấm **Runner** (dòng trên cùng, icon xanh) → tab **Build Phases** → mục
**Copy Bundle Resources** phải có `GoogleService-Info.plist`.

Thao tác này sửa `project.pbxproj`, nên nhớ commit lại sau khi làm — không thì lần clone
sau lại phải làm lại từ đầu. Bản thân file plist thì đã được commit sẵn: `.gitignore` gốc
ghi `# KEPT: ios/Runner/GoogleService-Info.plist` đúng vì lý do đó.

## Bước 6 — Ký và bật capability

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

## Bước 7 — Đối chiếu build number

1. https://appstoreconnect.apple.com → **My Apps** → **Face Attendance**
2. Tab **TestFlight** → xem cột **Build**, lấy số lớn nhất
3. Phần sau dấu `+` trong `version:` của `pubspec.yaml` phải **lớn hơn** số đó

Đã kiểm tra 2026-08-07: TestFlight cho thấy bản **1.0.2 dùng đến build 12** (build 11 và 12,
cả hai đã hết hạn — bình thường, build TestFlight hết hạn sau 90 ngày). Số build chạy **liên
tục xuyên suốt** 1.0.0 → 1.0.1 → 1.0.2 chứ không đếm lại từ đầu mỗi phiên bản.

Nhưng **số build dùng chung với Play, và Play đã đi xa hơn**: bundle 13 từng được tải lên
rồi xoá khỏi bản nháp, bundle 14 đã gửi duyệt ngày 07/08/2026. **Google tính cả bundle đã
xoá là đã dùng**, nên 13 và 14 đều không dùng lại được nữa.

Vì vậy `pubspec.yaml` đang là **`1.0.4+15`** — 15 là số đầu tiên còn trống ở cả hai bên. Tên
phiên bản lên 1.0.4 chứ không phải 1.0.3, vì Android đã có một bản 1.0.3 đang chờ duyệt
build bằng cấu hình Firebase cũ; đặt tên riêng để sau này còn phân biệt được bản nào nói
chuyện với project nào.

> **Android lấy version từ chỗ khác.** `android/app/build.gradle.kts` đọc
> `flutter.versionCode` / `flutter.versionName` trong **`android/local.properties`**, và
> giá trị đó **thắng** `pubspec.yaml`. File này bị gitignore nên mỗi máy một khác, và bản
> clone mới thì không có file này, lúc đó Gradle mặc định về `1` / `1.0.0`.
>
> Truyền `--build-number` cho `flutter build apk` cũng **không** ghi đè được. Nên trước mỗi
> lần build Android phải mở `android/local.properties` kiểm tra hai dòng đó khớp
> `pubspec.yaml`, rồi đối chiếu tiếp với versionCode đang sống trên Play Console.

## Bước 8 — Build và upload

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

## Bước 9 — Gửi duyệt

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
| App mở được nhưng log báo `Push unavailable` | `GoogleService-Info.plist` không thuộc target Runner | Làm lại bước 5, kiểm tra Copy Bundle Resources |
| `No profiles for 'ai.azvision.attendance' were found` | Chưa chọn Team | Làm lại bước 6 |
| `pod install` lỗi CDN | Cache CocoaPods cũ | `pod repo update` rồi chạy lại |
| `The bundle version must be higher` | Build number không vượt bản đã có | Sửa `pubspec.yaml`, build lại |
| Không nhận diện được mặt khi test | ML Kit không chạy trên simulator | Cắm iPhone thật vào và chọn máy đó |

**Reviewer của Apple ngồi ở nước ngoài** và sẽ gọi thẳng vào VPS production. Nếu firewall
chặn IP ngoài Việt Nam thì họ dừng ở màn hình đăng nhập và từ chối, với lý do chung chung
là app không hoạt động. Kiểm tra điều này trước khi submit.

---

## Nợ kỹ thuật cần trả

### Quyền sở hữu Firebase

Project `faceattendance-9fe8d` — nơi server gửi push qua, và nơi cả hai app đăng ký — có
đúng một chủ sở hữu: `baolan1385@gmail.com`, Gmail cá nhân của lập trình viên đã nghỉ.
Không tài khoản nào của công ty có quyền gì trên đó.

Công ty giữ khóa `service-account.json` với quyền `roles/firebase.admin`, đủ để đăng ký app
và gửi push, nhưng **thiếu** `resourcemanager.projects.setIamPolicy` — nên không tự cấp
quyền console cho mình được, cũng không gỡ chủ cũ ra được. Project không thuộc tổ chức nào
(`parent = null`) và không gắn tài khoản thanh toán, nên Google cũng không có đường khôi
phục.

Hệ quả trước mắt: **không nạp được khóa APNs, nên push trên iOS không chạy.**

Hệ quả lâu dài nghiêm trọng hơn: nếu người đó xóa tài khoản Google hoặc thu hồi khóa, push
của **cả Android lẫn iOS** chết cùng lúc, kèm theo cả khóa Play Console dùng để upload tự
động.

Phương án dự phòng là chuyển sang `attendance-dee0e` — project công ty sở hữu, đã đăng ký
sẵn cả hai app. Firebase ở đây chỉ làm mỗi việc đưa thông báo (không Firestore, không
Storage, không Auth — dữ liệu thật nằm trong PostgreSQL trên VPS), nên chuyển không mất dữ
liệu nào. Cái phải trả: service account mới, sửa `FCM_PROJECT_ID` và
`GOOGLE_SERVICE_ACCOUNT_PATH` trên server, thay `google-services.json`, phát hành lại
Android. Rẻ khi chưa nhân viên nào đăng ký khuôn mặt; đắt dần về sau.

### HTTP không mã hóa

`Info.plist` đang mở `NSAllowsArbitraryLoads` vì server production trả lời trên IP trần
`171.244.41.218` không có chứng chỉ. Ngoại lệ phải mở toàn cục, do `NSExceptionDomains`
không nhận IP literal. Cái giá: mật khẩu, session token và ảnh khuôn mặt của nhân viên đi
qua mạng ở dạng không mã hóa — đúng lỗ hổng mà
`android/app/src/main/res/xml/network_security_config.xml` đã ghi lại.

Khi server có TLS, cần làm ba việc: xóa khối `NSAppTransportSecurity` trong `Info.plist`,
trỏ `AppConfig` sang `https://`, và xóa hẳn file network security config bên Android. Phần
`ServerConfig.compose()` đã xử lý sẵn tiền tố `https://` và cổng mặc định 443, nên không
phải sửa logic.
