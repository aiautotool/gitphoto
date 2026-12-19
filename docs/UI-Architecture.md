# Intelligent UI V2 · 0.8.4+29

Nhánh thử nghiệm `feature/intelligent-ui-v2` bắt đầu tại `e335ca7`, đã bao gồm `feature/local-photo-ai`. Xem [BRD và tiêu chí nghiệm thu](BRD-UI-V2.md).

## Giao diện

- `main.dart` nạp giao diện và chế độ nhà phát triển từ tùy chọn cục bộ. `design_system/vault_theme.dart` định nghĩa màu, chữ và kích thước nút. Lớp khóa ứng dụng vẫn bao quanh Navigator.
- `gallery.dart` giữ năm tab di động bằng IndexedStack. Dot khởi tạo khi mở lần đầu. Web và desktop giữ trình đọc kho hiện có. Thanh điều hướng trong `app/navigation.dart` chuyển sang biểu tượng có nhãn trợ năng khi màn hình hẹp hoặc chữ lớn.
- Lưới lấy ảnh theo trang. Bộ đệm trong bộ nhớ giữ tối đa 100 yêu cầu thumbnail 400 px theo mã ảnh và thời điểm sửa. Làm mới thư viện hoặc chuyển sang trạng thái paused sẽ xóa bộ đệm này.
- Vault hiển thị trạng thái và hàng đợi hiện có. Không thay đổi định dạng khóa, manifest, dữ liệu mã hóa hay cơ chế xác minh trước khi giải phóng bộ nhớ.

## Tìm kiếm và xử lý tại máy

- `app/search_service.dart` dùng bộ phân tích truy vấn nhãn và phạm vi ngày hiện có. Tìm kiếm di động và trình đọc web dùng chung bộ lọc. Dot dùng phần khớp văn bản cho yêu cầu đã phân tích. Các lệnh gợi ý lấy từ JSON nhúng, được đối chiếu với danh sách kỹ năng chỉ đọc. Việc thực thi vẫn qua bộ xử lý Skill trong Dot.
- Ảnh trùng được xác định trong một kho theo kích thước và toàn bộ mã khối theo thứ tự của từng tài nguyên trong manifest đã giải mã. Bỏ qua video độc lập. Không kiểm tra lại blob từ máy chủ và không phát hiện bản trùng chỉ có trên điện thoại.
- Khi bật Kỷ niệm, tác vụ khám phá áp dụng quy tắc riêng tư trước khi so sánh dấu vân tay hình ảnh với tối đa tám ảnh liền trước trong hai phút. Trả về tối đa 12 nhóm gần giống. Không xóa ảnh. Thẻ gợi ý dùng lịch sử xem, mục yêu thích và loại kỷ niệm từ mô hình hiện có. Lỗi sao lưu được ưu tiên.
- OCR chỉ chạy theo yêu cầu trên iOS bằng Vision với ảnh xem trước cục bộ. Kết quả chỉ dùng trong phiên xem, chưa lập chỉ mục cho tìm kiếm toàn thư viện. Không gửi nội dung OCR hay ảnh tới API AI.

## Kiểm tra trước khi phát hành

Chạy `flutter analyze` và `flutter test`. Các bài kiểm thử V2 bao gồm thanh điều hướng sáng/tối, kích thước màn hình, truy vấn, gợi ý, quyền riêng tư và nhận diện bản trùng. Trước khi hợp nhất cần kiểm tra thực tế với 10.000 ảnh, đọc chữ trên iPhone, khóa và mở lại ứng dụng, nâng cấp kho cũ, mất mạng, sao lưu khi duyệt ảnh và đo bộ nhớ trên thiết bị. Bản dựng thành công không thay thế các kiểm tra này.
