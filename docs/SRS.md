# KCT Vault | SRS 2.0 · Dự thảo triển khai

Nguồn chuẩn là [BRD v2](BRD-v2.txt). Phạm vi nghiệm thu đầu tiên là một ảnh do chủ kho chọn. Mỗi lần thử tạo một đối tượng độc lập. Chưa dùng kho này làm bản sao duy nhất.

## Hợp đồng v0.1

| ID · BR | Đầu vào và xử lý bắt buộc | Điều kiện đạt |
|---|---|---|
| S01 · 001–003 | Chủ kho nhập owner/repo và token giới hạn Contents đọc/ghi. GET thông tin kho trước mỗi lần đọc hoặc ghi. | Chỉ chấp nhận private, đúng tên và quyền tương ứng. Lỗi xác thực, quota, xung đột phải dừng. Không gửi token tới máy chủ trung gian. |
| S02 · 004 | Tạo bí mật khôi phục 256 bit bằng CSPRNG hoặc nhập lại. Chỉ giữ trong phiên. | Sai độ dài bị từ chối. Sai khóa không trả dữ liệu. Khi mất khóa không có đường khôi phục khác. |
| S03 · 005–009 | Chọn JPEG, PNG hoặc HEIC qua bộ chọn hệ thống. Đọc nguyên byte từ 1 byte đến 8 MiB. Mã hóa theo [V1](../KCV_FORMAT.md). | Chỉ gửi blob KCV với tên ngẫu nhiên. Đầu ra dài N+44. Không gửi tên gốc, hash, khóa hay EXIF rời. |
| S04 · 014,025 | PUT tạo mới, GET lại dạng raw, xác thực GCM và so SHA-256 với nguồn. | Chỉ báo đã xác minh sau khi khớp. Nếu mất phản hồi, giữ mã đối tượng để đọc lại. Không ghi đè, không xóa nguồn. |
| S05 · 026,028 | Thiết bị B nhập cùng kho, mã và khóa. Chọn lại bản gốc để đối chiếu độc lập nếu có. | Hiển thị hash dữ liệu giải mã, kích thước và overhead. Phân biệt xác thực GCM với đối chiếu nguồn. Ghi riêng số liệu GitHub báo cáo. |

## Nghiệm thu qua các bản

- 0.1 kiểm AC-001–003, 006–010, 012–015, 018–019 trong phạm vi một blob. Dùng kho riêng đã có nhánh mặc định. Đo thời gian mã hóa riêng với mạng. Tắt mạng sau PUT và thử đọc lại. Đổi một byte, khóa hoặc ID phải thất bại.
- 0.2 (003,007,013,019–020,024) tạo vault.json và danh mục phân đoạn mã hóa. Mở lại không ghi đè. Lưới chỉ tải thumbnail theo nhu cầu. Xóa cache không đổi kho.
- 0.3 (006,011–012,021) đọc luồng, HMAC chống trùng, manifest xác thực thứ tự, số khối, độ dài và hash. Thử video vượt RAM khả dụng, thiếu và tráo khối. Không công bố file chưa hoàn chỉnh.
- 0.4 (014–015,025–026) lưu hàng đợi bền vững, retry có backoff, cập nhật index có điều kiện theo phiên bản. Hai máy ghi đồng thời phải giữ cả hai bản ghi. Chỉ Synced sau xác minh toàn bộ và commit index.
- 0.5 (016–018) mobile tuân thủ quyền Photos và lịch nền OS, desktop theo dõi thư mục đã chọn, Web dùng chọn/kéo thả khi mở trang. Thu hồi quyền phải dừng đọc.
- 1.0–1.1 (010,022–024,027–030) kiểm album, tìm kiếm, LRU, xuất kho, thùng rác và khôi phục trước khi cho xóa local có xác nhận. Giới hạn tải lên 1 GB cho mỗi tệp, không áp trần tổng dung lượng kho.

## Điều kiện phát hành

Dùng chung Dart cho sáu target. Adapter xử lý quyền, file, lưu bí mật và tác vụ nền. Web yêu cầu HTTPS hoặc localhost. Không lưu token trong browser storage. Mỗi target phải build và đọc vector chuẩn, sau đó thử A → B với JPEG và HEIC thật. Ghi OS, SDK, số byte, thời gian, hash khớp, chênh lệch dung lượng repo sau khi cập nhật và mã lỗi đã loại bí mật. Kiểm tra log và lịch sử Git. Không suy ra giới hạn dịch vụ từ một lần PUT. Đối chiếu điều khoản trước khi mở rộng.
