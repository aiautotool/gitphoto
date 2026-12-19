# KCT Vault · Kỷ niệm

## Kiểm kê và thứ tự triển khai

Mốc 0.7.7 có PhotoManager, Apple Vision, nhãn sửa tay và quy tắc trong SmartStore, PeopleIndex riêng trên máy, kho thumbnail KCV, trình xem ảnh và video, Workmanager và hàng đợi sao lưu GitHub. Ứng dụng chưa có cơ sở dữ liệu Drift hoặc cơ chế tạo câu chuyện. Không di chuyển hay thay đổi định dạng ảnh cũ.

1. Dựng chỉ mục bổ sung theo khóa kho, kiểm tra quyền và bộ lọc trước khi đọc thumbnail. Lưu tiến độ bằng kết quả từng ảnh.
2. Tính chất lượng, nhóm thời gian và nội dung, lọc trùng, xếp hạng. Dùng chung bộ lọc cho bản tự tạo và bản đã lưu.
3. Gắn trang Kỷ niệm vào Thư viện. Thêm xem, chỉnh sửa, ẩn và lưu.
4. Tách lịch nhắc, xuất phim và đồng bộ khỏi quá trình tạo. Chỉ cho phép tính năng có adapter hoạt động.
5. Kiểm thử dữ liệu cũ, lỗi giải mã, trường hợp ngoại tuyến và giới hạn nền tảng. Đo riêng thời gian tạo từ chỉ mục và thời gian đọc ảnh.
