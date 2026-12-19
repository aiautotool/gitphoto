# Identity & Key Management V2 · build 31

## Nâng cấp và khôi phục

1. Dùng build hỗ trợ V2 trên các thiết bị cần truy cập kho. Giữ bản sao khóa V1 ở nơi an toàn. Chọn **Vault → Trung tâm bảo mật → Nâng cấp bảo vệ V2** trên một thiết bị.
2. Xác thực bằng khóa màn hình. Nhập và xác nhận mật khẩu mới có ít nhất 12 ký tự. Cất mã khôi phục riêng trong trình quản lý mật khẩu.
3. Lưu gói khóa đã mã hóa ngoài thiết bị. Trên iPhone, chọn **Lưu vào Tệp** để xuất .kcv2. Có thể lưu nguyên chuỗi gói trên nền tảng khác. Chỉ xác nhận sau khi đã lưu. Giữ riêng gói và thông tin mở khóa.
4. Ứng dụng kiểm tra kho private và ghi một đối tượng xác minh mã hóa. Nếu máy bị tắt sau khi ghi dấu và trước khi lưu cấu hình cục bộ, nhập lại đúng gói vừa lưu. Không nâng cấp độc lập trên điện thoại thứ hai.
5. Máy mới cần quyền GitHub cho kho, gói V2 và mật khẩu hoặc mã khôi phục. Chọn kho rồi **Nhập gói khóa V2**. Nếu đã có khóa V1, có thể nhập từ Trung tâm bảo mật. Trên web, dán chuỗi gói vào ô Recovery Key và chọn tìm trong Vault. Nhập mật khẩu hoặc mã khôi phục trong hộp thoại tiếp theo.
6. Đổi mật khẩu, thay mã khôi phục hoặc khóa chính yêu cầu xác thực thiết bị và mở một khe khóa hiện có. Luôn lưu lại gói mới. Thay đổi này có hiệu lực cục bộ. Cập nhật các thiết bị khác theo kế hoạch riêng. Mất mọi bản sao khóa và thiết bị đã liên kết sẽ khiến dữ liệu không thể khôi phục.

## Mô hình đe dọa

- Người có token GitHub có thể đọc ciphertext, thời điểm commit và kích thước, gây gián đoạn, tua lại hoặc xóa dữ liệu. Kiểm tra SHA và AEAD phát hiện nội dung thay đổi nhưng không chứng minh được tính mới nhất của toàn bộ lịch sử. Giữ bản sao lưu độc lập.
- Google Sign-In liên kết người dùng trên máy. Bản di động đọc UserInfo qua HTTPS từ máy chủ OpenID Connect của Google, không theo redirect. Đối chiếu sub với SDK và kiểm tra email_verified. Issuer được cố định theo nhà cung cấp. Email chỉ phục vụ hiển thị. Không dùng JWT do người dùng truyền vào. Bản ghi đời 2 vẫn đọc được. Phiên web chỉ lưu trong bộ nhớ.
- Quyền sở hữu khi đổi tài khoản được xác minh qua thiết bị tin cậy và tài khoản Google mới. Chưa có danh sách thiết bị tập trung hoặc thu hồi từ xa. Xác thực Google không cấp quyền giải mã. OAuth GitHub mới được kiểm tra quyền và dấu kho hiện tại trước khi thay phiên đang dùng.
- Thiết bị đang mở, bị kiểm soát hoặc bị trích xuất Secure Storage nằm ngoài phạm vi bảo vệ của khóa giao diện. Khe thiết bị dùng khóa ngẫu nhiên trong Secure Storage cho phép chạy nền. Xác thực hệ thống được áp dụng ở giao diện quản lý. Đây không phải khóa phần cứng yêu cầu sinh trắc học với từng lần giải mã.
- Token lộ cần thu hồi ở nhà cung cấp và kiểm tra tài khoản. Nếu lộ khóa chính hoặc khóa nội dung, phải đánh giá các đối tượng và bản sao liên quan. Đổi mật khẩu, thay mã hoặc thay khóa chính không thu hồi gói cũ. Lịch sử Git, bản clone và dữ liệu đã sao chép vẫn tồn tại. Chế độ thay DEK giữ khóa nội dung trung gian, không đủ khi chính khóa đó đã lộ.

## Vòng đời và định dạng

- Mỗi kho V2 có Vault ID ngẫu nhiên 128 bit. Khóa chính, mã khôi phục, khóa thiết bị và khóa nội dung V2 sinh độc lập bằng nguồn ngẫu nhiên an toàn 256 bit. PBKDF2-HMAC-SHA256 với salt 16 byte mới và 600.000 vòng tạo KEK mật khẩu. Các khe bọc khóa chính bằng AES-256-GCM với ngữ cảnh riêng.
- Khóa chính bọc hai khóa độc lập. Khóa V1 duy trì định danh, chỉ mục và khả năng đọc kho cũ. Khóa nội dung V2 dẫn xuất khóa bọc theo mã đối tượng bằng HKDF-SHA256. Thay khóa chính bọc lại cả hai, giữ nguyên dữ liệu. Mỗi đối tượng V2 có DEK mới. Header 16 byte chứa phiên bản và thế hệ DEK, kế tiếp là DEK đã bọc 60 byte và nội dung mã hóa. Chi phí 104 byte. Header, mã đối tượng và DEK đã bọc được xác thực. Reader phân biệt V1 và V2, không thử giải mã V1 khi xác thực V2 thất bại.
- SmartStore, bộ đệm ảnh, bản ghi AI, Kỷ niệm và Dot dùng cùng bộ mã KCV khi gắn với kho. Dữ liệu cũ giữ nguyên đến lần ghi mới. Kho tìm kiếm độc lập trước khi kết nối và chỉ mục khuôn mặt riêng trên thiết bị giữ cơ chế bảo vệ trước đó.
- Gói di động chứa các khe mật khẩu, khôi phục, hai khóa đã bọc và mã xác thực HMAC-SHA256. Không chứa khóa thiết bị, token hoặc thông tin tài khoản. Chỉ ghi đè bản ghi đang hoạt động sau khi đọc lại và mở được bản tạm. Điểm chuyển là một lần ghi Secure Storage. Nếu gián đoạn trước đó, ứng dụng đọc bản cũ. Nếu gián đoạn sau đó, ứng dụng đọc bản mới. Không xóa dữ liệu gốc khi khởi động.
- Tệp .kcvkey cũ chỉ chứa khóa V1. Không dùng tệp đó thay gói V2. Thiết bị chạy bản cũ không hiểu V2, cần ngừng ghi vào kho bằng các phiên bản đó.

## Chuyển kho

Tạm dừng sao lưu để giữ nguồn ổn định. Chọn kho đích private có quyền ghi, chưa có dữ liệu KCV. Hai kho phải truy cập được bằng phiên GitHub hiện tại. Chế độ sao chép giữ ciphertext và kiểm tra SHA-256. Chế độ thay DEK giải mã và mã hóa lại từng đối tượng, đối chiếu SHA-256 của nội dung đã mở. Cả hai kiểm tra cây Git, các phần trong manifest và ghi dấu kho đích theo ID mới sau cùng.

Nếu gián đoạn, nhập lại cùng tên kho và chọn cùng chế độ. Checkpoint trong Secure Storage ràng buộc snapshot, kho nguồn, đích và chế độ. Khi tiếp tục, ứng dụng đọc lại để xác minh các tệp đã có, chỉ tải lên phần còn thiếu. Nếu snapshot thay đổi, quá trình dừng để tránh trộn hai phiên bản. Nguồn vẫn là kho hoạt động. Chọn kho đích trong Vault sau khi xác minh. Để quay lại, chọn kho nguồn. Không tự xóa tệp, commit hoặc kho. Không đồng bộ ngược các thay đổi sau khi chuyển.

## Giới hạn nghiệm thu

Kiểm thử bằng fixture KCV V1 và máy chủ GitHub giả lập. Chưa di chuyển kho ảnh thật, chưa kiểm thử Face ID và xuất nhập tệp trên iPhone thật, chưa kiểm thử mất điện tại lớp Keychain, chưa kiểm toán bảo mật độc lập. Google Console vẫn cần các bước trong [Identity Foundation](Identity-Foundation.md). Không triển khai Registry Cloudflare tùy chọn.
