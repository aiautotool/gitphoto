# KCT Vault · 0.8.6

[Quản lý khóa V2](docs/Key-Management-V2.md) là bản thử nghiệm tự chọn trong **Vault → Trung tâm bảo mật**. Lưu gói V2 và mã khôi phục riêng trước khi nâng cấp. Thiết bị dùng bản cũ sẽ không đọc được dữ liệu V2.

[Identity Foundation P0](docs/Identity-Foundation.md) bổ sung liên kết Google theo từng kho trên thiết bị. Đăng nhập Google không thay thế khóa khôi phục. Bản thử nghiệm cần xác nhận cấu hình OAuth của KCT Vault trước khi đăng nhập thật.

Bản thử nghiệm [Intelligent UI V2](docs/UI-Architecture.md) trên iOS và Android có năm tab **Ảnh**, **Bộ sưu tập**, **Kỷ niệm**, **Dot** và **Vault**. Chọn giao diện trong Cài đặt. Các công cụ thử nghiệm nằm trong chế độ nhà phát triển.

Vuốt lên khi xem ảnh trên máy để xem thông tin hoặc tìm ảnh cùng ngày. Trên iPhone, chọn **Đọc chữ trong ảnh** để nhận dạng văn bản cục bộ. Trong **Bộ sưu tập**, thử **Chưa sao lưu**, **Ảnh trùng trong Vault** hoặc **Tháng trước**. Khả năng tìm kiếm phụ thuộc vào các ảnh đã cấp quyền và danh mục Vault đã tải.

Chạm bong bóng **Dot** trong Ảnh hoặc Bộ sưu tập để mở trợ lý, hoặc mở tab **Dot**. Kéo bong bóng để đổi vị trí, thả tay để ghim vào cạnh gần nhất. Thử “Tìm ảnh biển năm ngoái”, “Bỏ video ra”, rồi “Tạo album từ kết quả này”. Kiểm tra bộ lọc và nhập tên trước khi lưu. [Phạm vi Dot Mini](docs/BRD-Dot-Mini.md#build-26).

Trên iOS, chế độ nguồn điện thấp vẫn cho phép phân tích khi đang mở app hoặc đang sạc. Máy quá nóng hoặc pin dưới 15% khi không sạc sẽ tạm dừng phân tích.

**Hỏi KCT Vault** đang thử nghiệm trong Kỷ niệm trên điện thoại. [Cách dạy khái niệm và phạm vi hỗ trợ](docs/AI-Architecture.md).

Mở **Thư viện → Kỷ niệm → Bật Kỷ niệm** để nhóm ảnh ngay trên điện thoại. Khi có quyền thông báo, Kỷ niệm tự lập lịch trên iOS. Có thể tắt trong Tùy chọn kỷ niệm. **Đồng bộ bản đã lưu** là tùy chọn riêng. Chỉ các câu chuyện đủ điều kiện mới được đồng bộ. Xem [phạm vi hỗ trợ và bảo mật](docs/MEMORIES.md).

**Thứ tự tải lên** xét dung lượng tăng dần trên toàn bộ danh sách chờ. Mục chưa rõ dung lượng xếp cuối danh sách. Nếu cùng kích thước, ảnh chụp muộn hơn đứng trước, sau đó đến mã thư viện. Live Photo dùng dung lượng tài nguyên ảnh để xếp thứ tự, vẫn sao lưu cả video đi kèm. Danh sách được lập lại mỗi lượt đồng bộ, bỏ qua mục đã xác minh. Hạng trong tab Chờ thay đổi khi mục phía trước được xử lý.

Google Takeout áp dụng cùng thứ tự trong từng ZIP theo thời điểm UTC để giữ vị trí khi chuyển múi giờ. ZIP đang nhập dở từ phiên bản cũ được quét lại một lần theo thứ tự mới và đối chiếu trùng trước khi thêm. Không lưu danh sách ưu tiên trên GitHub.

**Vault → Hàng đợi** hiển thị các mục trong thư viện được cấp quyền trên máy. Vòng tiến độ dựa vào dấu xác minh cục bộ, không kiểm tra lại toàn bộ GitHub mỗi lần mở. Lỗi hiển thị trong phiên. Thử lại và tạm dừng áp dụng cho cả phiên đồng bộ.

**Dung lượng** hiển thị ước tính của kho và dung lượng ảnh thu nhỏ. Dọn bộ nhớ đệm chỉ xóa ảnh thu nhỏ trên thiết bị. **Vault → Khôi phục Vault** mở quy trình nhập khóa và tải từng mục từ thư viện GitHub.

**Cài đặt → Bảo mật** trên iOS cho phép khóa giao diện ngay hoặc tự khóa khi mở app và khi vào nền. iOS xác thực bằng sinh trắc học hoặc mật mã thiết bị. Tùy chọn mặc định tắt. Khóa giao diện vẫn cho phép sao lưu nền và không thay thế tệp khóa khôi phục.

Trên iPhone chọn **Vault → Đăng nhập GitHub**. Dán mã một lần được tự sao chép trên github.com/login/device, cấp quyền rồi quay về ứng dụng. Chọn kho private có quyền ghi hoặc tạo kho riêng. Lưu khóa khôi phục ngoài thiết bị trước khi bật. Không gửi khóa cho bất kỳ ai.

Ứng dụng yêu cầu scope repo của OAuth App KCT Vault. Quyền này bao trùm các kho khác mà tài khoản có thể truy cập. Chỉ chọn kho dành riêng cho dữ liệu cá nhân và không có cộng tác viên nếu muốn giữ riêng tư. Ngắt kết nối xóa phiên cục bộ và giữ khóa kho. Thu hồi quyền tại [GitHub Applications](https://github.com/settings/applications).

Tự quét khi mở, quay lại, mỗi hai phút khi đang mở và khi hệ điều hành cấp lịch nền. Khi mở app, đồng bộ có thể dùng mạng di động. Trong **Sao lưu**, mặc định chỉ yêu cầu Wi-Fi không tính phí cao theo iOS. Tùy chọn cắm sạc đã lưu được giữ nguyên. Mở **Trạng thái chạy nền** để kiểm tra lịch, điều kiện còn thiếu và lần chạy gần nhất. Khi bấm Tạm dừng, ứng dụng hủy lịch mới. Khối mã hóa đã giao cho URLSession có thể tiếp tục gửi, ứng dụng chỉ đánh dấu đã sao lưu sau khi tải lại và xác minh. iOS quyết định lịch chạy. Tác vụ đang truyền có thể hoàn tất khi đổi mạng. Ảnh tĩnh giới hạn 1 GB mỗi ảnh. Video kể cả trên 1 GB được đọc từng khối tối đa 8 MiB, mã hóa riêng và lưu dưới một mục duy nhất. Khi xem từ GitHub hoặc tải về, ứng dụng tự ghép theo thứ tự đã xác thực. Cần dung lượng trống cho cả video và phải chờ tải đủ trước khi phát. Không áp trần cộng dồn cho kho. Giới hạn của GitHub vẫn áp dụng. Tạm dừng ngăn lần ghi sau, yêu cầu đã gửi có thể vẫn hoàn tất. Mỗi phần được tải lại để kiểm chứng, có thể phát sinh nhiều lưu lượng và commit. Chưa có màn hình khôi phục toàn bộ thư viện. Xem [định dạng](KCV_FORMAT.md) và giữ bản gốc.

## Tìm kiếm và album thông minh · BRD v2.1

Mở kính lúp trong **Thư viện**, biểu tượng album thông minh trong **Album** hoặc **Cài đặt → AI trên máy và nhãn ảnh**. Mở phần AI để bật gán nhãn cho kho đang dùng. Mặc định tắt. Trên iOS, Vision là thành phần của hệ điều hành. Không tải thêm mô hình và không gọi dịch vụ phân tích từ xa. Khi pin yếu, bật tiết kiệm pin hoặc máy quá nóng, app hoãn phân tích. Sau tối đa 3 giây chờ suy luận trước khi tải lên, app có thể sao lưu và để trạng thái AI_PENDING. Ảnh iPhone cũ được quét từng đợt. Có thể quét lại ảnh thu nhỏ bằng tay, kể cả ảnh Takeout đã có trong cache.

- Tìm bằng nhãn, tên tệp, loại và thời gian. Ví dụ `#bien 2025`, `coffee -video`, `chó | mèo`. Kết quả mới nhất đứng trước. Chọn **Lưu album** nếu muốn giữ quy tắc. Quy tắc này sẽ được đồng bộ mã hóa cùng kho.
- Chạm biểu tượng thẻ trong chi tiết hoặc nhấn giữ một kết quả để thêm, sửa, từ chối hoặc xác nhận nhãn. Mốc 0,75 cho tự gán và 0,45 cho gợi ý là ngưỡng thử nghiệm. Điểm mô hình không phải xác suất đúng đã được hiệu chuẩn.
- Thay đổi nhãn ghi vào chỉ mục mã hóa cục bộ trước. Bật sao lưu để đồng bộ với kho riêng. Nhãn tạo khi chưa chọn kho dùng khóa cục bộ riêng và không tự di chuyển sang kho khác. Sau khi khôi phục khóa, mở **Thư viện → GitHub** để tải lại danh mục, ảnh thu nhỏ và nhãn. Làm mới màn hình tìm kiếm khi tải xong.
- Trên iPhone, mở **Album → Album thông minh → Album Người**, bật tính năng rồi chọn **Quét ảnh chưa xử lý**. Apple Vision so sánh các vùng khuôn mặt trên ảnh xem trước. Ảnh nhỏ, mờ hoặc nghiêng có thể bị bỏ qua. Gợi ý dựa vào độ giống hình ảnh, có thể sai. Chạm một khuôn mặt đã xác nhận để đặt ảnh đại diện. Gợi ý xét cả ảnh đã chọn và các ảnh đã xác nhận cùng phiên bản Vision trong nhóm, bỏ qua ảnh đã có người này. Chạm gợi ý để xem ảnh trước khi quyết định. Mục **Tự động** gom các khuôn mặt chưa đặt tên khi mở lại album và sau khi quét. Mỗi thẻ có số lượng ảnh. Chạm thẻ để kiểm tra, bỏ chọn ảnh sai, tách riêng hoặc xác nhận nhiều ảnh cùng lúc với tên mới hoặc tên đã có. Nhấn giữ một ảnh trong nhóm gợi ý để xem ảnh gốc. Chỉ các liên kết đã xác nhận mới được dùng làm danh tính trong Kỷ niệm.
- Album Người mặc định tắt. Ảnh cắt, đặc trưng, tên và lựa chọn được mã hóa riêng trên máy, loại khỏi sao lưu iCloud và không gửi lên GitHub. Recovery Key của Vault không khôi phục được các nhóm này. **Xóa dữ liệu Người trên máy** xóa chỉ mục và khóa riêng, giữ nguyên ảnh gốc.
- Desktop và web sử dụng **Tìm trong Vault và quản lý nhãn** trong biểu mẫu có sẵn. Cần nhập đúng kho, token và khóa. Chỉ mục giải mã tồn tại trong phiên. Phiên bản này chưa tích hợp phân loại tự động ngoài iOS, chưa triển khai tìm kiếm ngữ nghĩa, OCR hoặc phân tích nhiều khung hình. Không có dữ liệu khuôn mặt riêng được đồng bộ.
- Không dùng nhãn AI làm bằng chứng để xóa ảnh. Chưa nghiệm thu độ chính xác, tốc độ trên 10.000 ảnh hay toàn bộ ma trận thiết bị của BRD.

## Google Photos qua Takeout trên iPhone

1. Bật sao lưu vào đúng kho GitHub private và lưu khóa khôi phục. Mở **Vault → Google Photos → Mở Google Takeout**.
2. Đăng nhập trên trang Google, bỏ chọn tất cả và chỉ chọn Google Photos. Ảnh tĩnh trên 1 GB được bỏ qua. Để nhập lại video lớn từng bị bỏ qua trong ZIP đã đánh dấu hoàn tất, chọn nhập ZIP đó một lần nữa.
3. Chọn Thêm vào Drive, lịch 2 tháng một lần trong một năm và ZIP 1 GB. Chọn Tạo bản xuất. Gia hạn lịch sau một năm. Các tệp trên Drive chiếm dung lượng và chưa được KCT Vault mã hóa.
4. Sau khi nhận email hoàn tất, mở Google Drive và đăng nhập. Trong Tệp, bật Drive ở Duyệt → … → Sửa. Trong KCT Vault chọn **Liên kết thư mục Takeout**. Chọn đúng thư mục riêng chứa trực tiếp các tệp `takeout-*.zip`.
5. Nếu nhà cung cấp không cho chọn thư mục hoặc không duy trì quyền đọc, dùng **Nhập ZIP một lần** cho từng phần, hoặc chép ZIP vào thư mục đã liên kết trong Tệp. Không cần thêm ảnh vào Photos.

KCT Vault lưu quyền đọc thư mục trong Keychain theo kho. Không đăng nhập Google trực tiếp trong app. Khi mở ứng dụng và khi iOS cấp lịch xử lý dài, app tìm ZIP mới theo tên, kích thước và ngày sửa. Chọn Ngắt liên kết thư mục để dừng tự nhập. Tệp trong thư mục đã liên kết có thể tiếp tục từ mục đã xác minh gần nhất. Nếu Drive yêu cầu mở khóa, hãy thử lại khi máy mở. Với ZIP chọn một lần, giữ ứng dụng mở. Cần chỗ trống tạm cho một ZIP và một mục giải nén. App không xóa dữ liệu nguồn.

App xử lý các định dạng ảnh và video được hỗ trợ dưới Takeout/Google Photos, kiểm tra CRC, ưu tiên ngày chụp trong JSON cùng ZIP nếu tìm thấy, nếu thiếu dùng thời gian sửa trong ZIP. Tệp ngoài phạm vi này bị bỏ qua. So sánh chuỗi mã khối và kích thước với bản sao đã có, giữ nguyên mục cũ khi trùng. Mục mới có nhãn Google Photos trong màn hình chi tiết. Không tự ghép cặp Live Photo từ Takeout. Kiểm tra lại các mục và khóa trước khi tự dọn dữ liệu ở nơi khác.

## Thư viện hợp nhất và kiểm tra kho

**Thư viện → Tất cả** ghép theo ngày chụp, ưu tiên mục Photos khi có liên kết đúng phiên bản với mã bản sao. Ảnh cũ chưa có liên kết có thể xuất hiện hai lần. Liên kết sau khi tải về chỉ phục vụ hiển thị và không cấp quyền xóa. Có thể lọc riêng iPhone hoặc GitHub. Danh mục và ảnh thu nhỏ trong bộ nhớ đệm đều được mã hóa. iOS có thể thu hồi bộ nhớ đệm khi thiếu dung lượng. Xem bản gốc chỉ còn trên GitHub cần có mạng.

**Vault → Kiểm tra kho GitHub** đọc lại danh mục và mọi phần của từng bản gốc, xác thực mã hóa, mã nội dung và kích thước, rồi kiểm tra lại phiên bản các đối tượng đã đọc. Kết quả chỉ bao gồm các mục còn trong danh mục tại lúc bắt đầu, không phát hiện được bản ghi đã bị xóa trước đó. Lưu lượng có thể tương đương toàn bộ kho. Không ghi ảnh vào Photos. Giải phóng dung lượng luôn quét lại độc lập.

## Trạng thái và xóa từng mục trên iPhone

Lưới hiển thị kết quả sao lưu tự động gần nhất theo kho, mã Photos và thời điểm sửa. Dấu xanh không phải phép kiểm tra trực tuyến liên tục. Bản sao thử nghiệm thủ công không có liên kết với mục Photos.

Mở mục có dấu xanh rồi chạm thùng rác. Trước khi hỏi xác nhận, ứng dụng đọc lại từ GitHub ở chế độ chỉ đọc, giải mã và đối chiếu từng khối cùng bản ghi danh mục. Live Photo cần đủ cả hai tài nguyên. Không cho xóa mục có chỉnh sửa. Nếu bật Ảnh iCloud, xóa trong Photos có thể xóa trên cả iCloud và thiết bị khác. Không có chức năng tự xóa hoặc dọn Đã xóa gần đây.

## Xem và tải từ kho

Chọn **Thư viện → GitHub**. Ứng dụng đọc danh mục mã hóa của nhánh mặc định bằng khóa của kho đã chọn. Chạm một mục để tải bản gốc vào vùng tạm, giải mã và xem. Với Live Photo, màn hình xem hiện ảnh tĩnh. **Tải về Ảnh** ghi lại cả hai thành phần vào Photos. Video được tải đủ trước khi phát. Lưới đọc cache mã hóa trước khi cập nhật danh mục và ảnh thu nhỏ theo tối đa bốn luồng. Khi mở chi tiết, ảnh thu nhỏ hiện trước trong lúc tải bản gốc. Nếu kho cũ thiếu ảnh thu nhỏ, ứng dụng tìm ảnh tương ứng được cấp quyền trên iPhone. Đồng bộ tự động bổ sung tối đa 10 ảnh thu nhỏ mỗi lần quét nếu đối chiếu được bản gốc cục bộ. Với mục chỉ còn trên GitHub và không có ảnh thu nhỏ, lần mở chi tiết đầu tiên tạo bản xem trước cho các lần sau. Không tự tải tệp gốc từ GitHub để dựng lưới. Các file thủ công v0.1 không có danh mục nên vẫn cần công cụ thủ công.

## Giải phóng hàng loạt

Trong **Vault → Giải phóng dung lượng**, chọn **Quét tất cả ảnh và video**. Giữ ứng dụng mở và dùng Wi-Fi. Chỉ mục có dấu hoàn tất của kho hiện tại mới được đối chiếu lại, bao gồm mọi khối và manifest. Các mục đã chỉnh sửa, ảnh chụp liên tiếp hoặc có tài nguyên ngoài phạm vi hỗ trợ được giữ lại. Ứng dụng kiểm tra lại các blob và phiên bản tài nguyên trước khi yêu cầu Photos xóa. Xác nhận cả trong ứng dụng lẫn hệ thống. Không có thao tác xóa GitHub.

Dung lượng hiển thị là tổng số byte gốc của các mục đủ điều kiện. iCloud tối ưu dung lượng và thư mục Đã xóa gần đây có thể làm dung lượng trống thực tế khác đi. Luôn giữ Recovery Key và một bản sao độc lập. Hãy thử mở và khôi phục một mục trước khi dọn hàng loạt.

## Công cụ thủ công 0.1 trong Cài đặt

Thử nghiệm sao lưu một ảnh mã hóa bằng Flutter và Dart. [SRS](docs/SRS.md) · [KCV Binary V1](KCV_FORMAT.md) · [BRD gốc](docs/BRD-v2.txt)

## Chạy tại máy

Dùng Flutter 3.44.3 hoặc SDK tương thích với pubspec.lock.

```sh
flutter pub get
flutter run -d macos
# Hoặc
flutter run -d chrome
```

Chọn ảnh thử không nhạy cảm, tạo khóa, bấm **Thử tại máy**. Không cần token. Chỉ chọn file ảnh hợp lệ, bộ chọn lọc theo định dạng nhưng codec xử lý byte bất kỳ. Dữ liệu nằm trong RAM và giới hạn ở 8 MiB. Không có hàng đợi, album, khôi phục ra ổ đĩa hoặc đồng bộ nền.

## Thử GitHub từ A sang B

1. Dùng kho thử private của riêng bạn, có nhánh mặc định và cho phép commit trực tiếp. Tạo fine-grained token chỉ cho kho đó với Contents đọc/ghi. Giữ nguyên chế độ private suốt phiên. Kiểm tra trước yêu cầu không loại trừ trường hợp kho đổi trạng thái trong lúc truyền.
2. Trên A, lưu Recovery Key vào trình quản lý mật khẩu. Nhập owner/repo và token trong ứng dụng. **Kết nối** kiểm tra metadata và quyền tài khoản. Ghi lại dung lượng ban đầu. Chọn ảnh, xác nhận và **Tải lên và xác minh**. Lưu mã đối tượng riêng cho từng lần thử. Kiểm tra SHA-256 khớp và chỉ một blob mới trong lịch sử Git.
3. Trên B, nhập kho, token, mã và khóa. **Đọc và giải mã** xác thực và tính hash trong bộ nhớ. Chọn cùng bản gốc trước khi đọc để đối chiếu byte thông qua SHA-256. Thử khóa sai và xác nhận ứng dụng không trả hash. Đóng phiên khi xong. Không dán bí mật vào chat, issue, lệnh shell hoặc log.
4. Nếu mạng ngắt, đọc lại mã vừa tạo trước khi thử ghi mới. Mỗi PUT mới tạo một đối tượng riêng. Không tự chống trùng. Lưu mã trước lần ghi tiếp theo. Dữ liệu cũ có thể còn trong lịch sử Git.
5. Kiểm tra lại dung lượng kho sau khi GitHub cập nhật thống kê. Ghi riêng chênh lệch KiB, kích thước blob và số commit. PoC chưa tạo thumbnail, manifest hoặc catalog. Không dùng số đo này để suy ra tổng chi phí vận hành.

[Contents API](https://docs.github.com/en/rest/repos/contents) hỗ trợ đọc raw cho file 1–100 MB, không hỗ trợ GET trên 100 MB. Base64 chỉ phục vụ PUT. [Chính sách sử dụng GitHub](https://docs.github.com/en/site-policy/acceptable-use-policies/github-acceptable-use-policies) cho phép hạn chế tài khoản gây tải quá mức. Chưa có cơ sở coi GitHub là kho ảnh dài hạn.

## Kiểm định

```sh
flutter analyze
flutter test
flutter test --platform chrome
node test/vector.cjs
dart run tool/benchmark.dart
```

Benchmark nhận thêm đường dẫn ảnh nếu muốn. Không có tham số thì dùng vùng byte 0. Một lần chạy Dart VM trên máy phát triển cho kết quả sau. Thời gian bao gồm tạo codec và dẫn xuất khóa, không tính mạng. Số liệu chịu ảnh hưởng JIT.

| Byte gốc | Byte KCV | Mã hóa | SHA-256 |
|---:|---:|---:|---|
| 1 048 576 | 1 048 620 | 200,667 ms | Khớp |
| 8 388 608 | 8 388 652 | 858,026 ms | Khớp |

Test dùng MockClient cho GitHub. Vector Node kiểm tra khả năng đọc trên VM và trình duyệt. CI định nghĩa sáu bản build debug. Build thành công chưa xác nhận quyền truy cập file, mạng, hiệu năng hay khôi phục trên thiết bị thật. Giữ bản gốc độc lập.

Ảnh mẫu cục bộ đã kiểm tra bằng cùng công cụ, không upload. JPEG 51 662 → 51 706 byte, HEIC 32 756 → 32 800 byte và PNG 5 292 → 5 336 byte. Cả ba khớp SHA-256. Mẫu lấy từ bộ test archive, hình nền hệ thống và icon dự án.

## Sao lưu khóa khôi phục

Trong **Cài đặt → Khóa khôi phục → Xuất tệp khóa**, xác thực trên iPhone và đặt mật khẩu riêng dài ít nhất 12 ký tự. Lưu tệp `.kcvkey` ngoài điện thoại và cất mật khẩu riêng. Chọn **Kiểm tra tệp khóa** khi có mạng để xác minh với kho GitHub trước khi đổi máy. Nếu mất cả khóa gốc và mật khẩu, tệp không thể giúp khôi phục ảnh.

Trên máy mới, đăng nhập GitHub, chọn đúng kho private cũ rồi chọn **Nhập tệp khóa**. Chọn tệp, nhập mật khẩu và xác nhận. Mở kho đã khôi phục và bật lại sao lưu nếu muốn.
