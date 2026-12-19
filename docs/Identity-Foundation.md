# Identity Foundation P0 · Google và khóa Vault

## Nguồn đã đối chiếu

[Commit Lịch Âm Việt](https://github.com/aiautotool/lichamviet/tree/fd6d020ac3cf262b84c4cc40e77d6bd69a0e26c7) dùng Expo, React Native, Google Sign-In và Firebase Auth. Đã đối chiếu `app.json`, `package.json`, `GoogleService-Info.plist`, `src/services/auth.ts`, `src/services/auth.web.ts` và `docs/modules/auth.md`. Bản web nguồn báo chưa hỗ trợ Google. Cây Git không có google-services.json, firebase_options.dart, credentials.json, client_secret_*.json, firebase.json, Info.plist native, Gradle, pubspec.yaml hay workflow GitHub Actions.

Dự án Firebase và Google Cloud là `lichamvn-4922d`, số `435063156240`. Web client công khai từ auth.ts nằm trong `lib/identity/mapping.dart`. Client iOS và Firebase App ID nguồn thuộc `com.trinhduy.lichamviet.dev`. Android nguồn dùng `com.lichamviet.app`. Không chuyển các định danh riêng này sang KCT Vault.

## Cấu hình của nhà phát triển

Kiểm tra [Firebase](https://console.firebase.google.com/project/lichamvn-4922d/settings/general) và [Google Auth Platform](https://console.cloud.google.com/auth/clients?project=lichamvn-4922d) trước khi đăng ký thêm. Chỉ tạo mục còn thiếu trong cùng dự án. Giữ nguyên client, quyền và URL đang dùng của Lịch Âm Việt. Xác minh thương hiệu, đối tượng, tài khoản thử nghiệm và trạng thái xuất bản trước khi phát hành.

- **iOS** cần app và client iOS đúng bundle `com.example.kctVault`. Tải plist của app này ngoài Git. Chạy `python3 tool/google_ios.py /path/to/GoogleService-Info.plist`, sau đó build lại. Script chỉ ghi client ID và scheme đã kiểm tra vào xcconfig bị Git bỏ qua. Ứng dụng kiểm tra lại scheme trong bundle trước khi gọi SDK. Bản thiếu client vẫn mở kho ngoại tuyến.
- **Android** cần OAuth Android cho `com.example.kct_vault` với SHA-1 tương ứng. Thêm cả SHA-256 khi đăng ký Firebase. Bản debug và cấu hình release hiện tại dùng cùng chứng chỉ debug trên máy phát triển. Kiểm tra riêng chứng chỉ phát hành và Play App Signing trước khi phân phối. SDK nhận serverClientId trực tiếp.
- **Web** dùng nút Google Identity Services theo chế độ popup. Xác minh Authorized JavaScript origins cho đúng scheme, host và port triển khai. Với `flutter run -d chrome --web-port 7357`, kiểm tra `http://localhost:7357`. Không yêu cầu redirect URI riêng cho luồng popup này. Chưa xác nhận tên miền production. Đăng xuất khi đóng phiên. Thông tin tài khoản chỉ tồn tại trong bộ nhớ của phiên web.

| Chứng chỉ máy phát triển | Giá trị |
| --- | --- |
| SHA-1 | 8B:F8:C4:C1:9D:D3:F8:0B:88:AE:3C:A2:7A:87:7D:AE:15:18:35:FF |
| SHA-256 | DD:F4:61:4D:C4:B7:14:B7:52:B4:10:62:D9:12:3C:E7:18:54:CD:5A:60:5F:11:CE:DF:C7:D7:25:32:43:54:77 |

## Phạm vi và kiểm thử

Ứng dụng dùng SDK Google Sign-In trực tiếp. Không tạo người dùng Firebase Auth, không đọc dữ liệu Lịch Âm Việt và không yêu cầu quyền Google Photos hoặc Drive. Google chỉ xác nhận tài khoản. Khôi phục kho vẫn cần khóa riêng và quyền truy cập GitHub.

Trên di động, chọn kho đã có khóa, mở Cài đặt và liên kết Google. Chạm tài khoản để đổi hoặc dùng nút gỡ. Xác nhận trên máy trước khi thay đổi. Gỡ liên kết chỉ xóa bản ghi cục bộ, không thu hồi quyền chung của dự án Google. Mỗi bản ghi Secure Storage chứa phiên bản, Google ID và email, phân vùng theo mã kho và dấu nhận diện có khóa. Không lưu token Google trong bản ghi. Bản ghi không phải bằng chứng cấp quyền phía máy chủ và không đồng bộ giữa các thiết bị.

Xuất lại tệp .kcvkey bằng mật khẩu mới giữ nguyên khóa Vault. Kiểm tra tệp mới trước khi cất. Tệp cũ vẫn mở được bằng mật khẩu cũ. Đổi tài khoản Google không thay đổi các tệp này.

Chạy `python3 -B tool/test_google_ios.py`, `flutter analyze` và `flutter test`. Kiểm thử trực tiếp sau khi có quyền Console gồm đăng nhập lần đầu, hủy đổi tài khoản, đổi thành công, gỡ khi mất mạng, mở lại kho sau khi phiên hết hạn và xác minh Lịch Âm Việt vẫn đăng nhập được. Kiểm tra cấu hình SDK theo [iOS](https://pub.dev/packages/google_sign_in_ios), [Android](https://pub.dev/packages/google_sign_in_android) và [web](https://pub.dev/packages/google_sign_in_web).

## Kết quả kiểm tra build 30

Đã kiểm tra package và SHA trên APK, bundle iOS và nút đăng nhập GIS trên web. Google trả về `400 origin_mismatch` khi mở popup từ `http://localhost:7357`. Cần bổ sung đúng origin này vào Web client hiện có để kiểm thử cục bộ. Bản iOS chưa có plist phù hợp. Chưa xác nhận đăng ký của Android trong Console và chưa hoàn tất đăng nhập tài khoản thật. Nếu nâng cấp từ bản web cũ, kiểm tra registrant được tạo mới có GoogleSignInPlugin trước khi phát hành.
