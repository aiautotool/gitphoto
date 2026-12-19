# KCT Vault · Kỷ niệm

## Kiểm kê và thứ tự triển khai

Mốc 0.7.7 có PhotoManager, Apple Vision, nhãn sửa tay và quy tắc trong SmartStore, PeopleIndex riêng trên máy, kho thumbnail KCV, trình xem ảnh và video, Workmanager và hàng đợi sao lưu GitHub. Ứng dụng chưa có cơ sở dữ liệu Drift hoặc cơ chế tạo câu chuyện. Không di chuyển hay thay đổi định dạng ảnh cũ.

1. Dựng chỉ mục bổ sung theo khóa kho, kiểm tra quyền và bộ lọc trước khi đọc thumbnail. Lưu tiến độ bằng kết quả từng ảnh.
2. Tính chất lượng, nhóm thời gian và nội dung, lọc trùng, xếp hạng. Dùng chung bộ lọc cho bản tự tạo và bản đã lưu.
3. Gắn trang Kỷ niệm vào Thư viện. Thêm xem, chỉnh sửa, ẩn và lưu.
4. Tách lịch nhắc, xuất phim và đồng bộ khỏi quá trình tạo. Chỉ cho phép tính năng có adapter hoạt động.
5. Kiểm thử dữ liệu cũ, lỗi giải mã, trường hợp ngoại tuyến và giới hạn nền tảng. Đo riêng thời gian tạo từ chỉ mục và thời gian đọc ảnh.

## Phạm vi 0.8.0+20

Mở Thư viện → Kỷ niệm → Bật Kỷ niệm. Cấp quyền cho những ảnh muốn dùng. Dùng cài đặt trong Kỷ niệm để quản lý nội dung và lịch nhắc. Nếu đã ẩn mục này, mở lại trong Cài đặt. Không cần kết nối GitHub để tạo câu chuyện từ ảnh có sẵn trên máy.

Bộ tạo xét ngày kỷ niệm, tuần, tháng, năm, sự kiện, chuyến đi, ảnh cũ và nhóm người đã xác nhận qua các năm. Thuật toán dùng thời gian, vùng vị trí gần đúng, nhãn có sẵn, độ sáng, độ nét và độ giống ảnh. Kết quả có thể gom nhầm chuyến đi hoặc bỏ sót ảnh. Phản hồi điều chỉnh trọng số. Chưa huấn luyện mô hình riêng. Khi thiếu nhãn hoặc vị trí, chỉ dùng tín hiệu còn lại.

| Nền tảng | Đã triển khai | Giới hạn và cách dùng |
| --- | --- | --- |
| iOS | Tạo và sửa, trình chiếu, đồng bộ thủ công, lịch nhắc, MP4. Build release | Cập nhật khi mở lại hoặc đang dùng ứng dụng. Lịch cục bộ lập trước 7 ngày, tối đa 3 lần trong 7 ngày. Mở lại để lập lịch tiếp |
| Android | Tạo và sửa, trình chiếu, đồng bộ thủ công. Build APK debug | Chưa có bộ xuất MP4 và lịch nhắc Android. Dùng trình chiếu trong app |
| macOS và web | Đọc bản đã lưu từ kho. Build macOS debug và web release | Trình đọc dùng danh mục đã giải mã. Tạo trên điện thoại rồi đồng bộ |
| Windows và Linux | Dùng chung mã trình đọc desktop | Chưa build do thiếu máy đích. Dùng web |

Chưa có tiến trình tạo liên tục khi ứng dụng đóng. Video xuất iOS dùng ảnh tĩnh, kể cả ảnh đại diện cho video, với bốn tỉ lệ 9∶16, 16∶9, 1∶1 và 4∶5. Chưa ghép đoạn phim gốc, nhạc, mẫu nâng cao hoặc xuất 4K. Xem video gốc trong thư viện. Chưa kiểm thử tương tác trên mọi nền tảng.

## Báo cáo bảo mật

- Drift schema 1 tạo tệp riêng theo khóa kho. Không sửa dữ liệu 0.7.7. Các bản ghi được mã hóa và xác thực bằng KCV trước khi ghi SQLite. Tên bảng, số dòng và kích thước vẫn có thể quan sát cục bộ.
- Khi chọn Đồng bộ bản đã lưu, ứng dụng kiểm tra kho riêng và khóa, mã hóa tiêu đề, loại, thứ tự, tham chiếu và các quy tắc loại trừ được hỗ trợ. Đường dẫn dùng mã dẫn xuất theo khóa. GitHub vẫn quan sát được thời điểm, kích thước và số bản ghi. Không gửi ảnh rõ, tên ảnh rõ hoặc vector khuôn mặt qua luồng này.
- Bỏ qua nhóm Người và Qua các năm cùng bản thiếu liên kết đã xác minh. Trên điện thoại nhận, cần ánh xạ đủ ảnh cục bộ. Hai bản sửa được giữ riêng. Quy tắc loại trừ được hợp nhất. Bỏ ẩn trên một máy có thể bị quy tắc cũ áp dụng lại. Ẩn hoặc sửa không thu hồi phiên bản đã lưu trên GitHub.
- Thông báo chung dùng mã tra cứu. Tệp MP4 do người dùng chủ động xuất có thể đọc được ở nơi lưu. Chọn nơi lưu riêng tư.
- Kiểm thử GitHub dùng HTTP mô phỏng, kiểm tra nội dung gửi, thử lại, xung đột và dữ liệu bị sửa. Chưa kiểm toán độc lập, chưa thử đồng bộ hai thiết bị qua kho thật hoặc khôi phục sau khi mất máy.

## Báo cáo hiệu năng

Chạy `dart run tool/memory_benchmark.dart` trên Mac. Một lượt đo với dữ liệu tổng hợp khi có tác vụ build khác chạy cùng lúc.

| Số bản ghi | Số câu chuyện | Thời gian nhóm và xếp hạng |
| ---: | ---: | ---: |
| 1.000 | 35 | 97 ms |
| 10.000 | 325 | 287 ms |
| 50.000 | 1.624 | 949 ms |

Phép đo chỉ tính hàm compose với dữ liệu trong RAM. Chưa đo đọc ảnh thật, tạo chỉ mục, giải mã, pin, bộ nhớ đỉnh hay thời gian đến khung hình đầu trên điện thoại. Chưa đủ dữ liệu để xác nhận mục tiêu hiệu năng BRD.

## Xác minh bản dựng

Flutter Analyze sạch, 55 kiểm thử qua. Đã cài và mở 0.8.0 build 20 trên iPhone 13 Pro Max Kct. Kiểm tra codec bằng biểu tượng đóng gói trong app đã ghi MP4 và giải mã được khung hình 720 × 1280, thời lượng phim 4 giây. Chưa kiểm thử chọn tệp đích, lịch nhắc thực tế hoặc dựng phim từ thư viện cá nhân.

## Ba bộ máy thông minh

| Bộ máy | Trách nhiệm |
| --- | --- |
| KCV Local Photo AI | Hiểu và phân loại ảnh trên máy, cung cấp nhãn và nhóm người đã xác nhận |
| KCV Memories AI | Chọn ảnh được phép hiển thị, gom sự kiện và kể lại kỷ niệm |
| KCV Learning Engine | Học từ thao tác yêu thích và cung cấp điểm ưu tiên cho Kỷ niệm |

Cá nhân hóa tiếp tục bật mặc định khi dùng Kỷ niệm. Mỗi lượt yêu thích cộng 10 điểm cho loại câu chuyện và 5 điểm cho một nhãn xuất hiện trên hơn nửa số ảnh nếu có. Điểm cộng tối đa lần lượt là 100 và 25. Bỏ yêu thích gỡ tín hiệu đã ghi. Các bộ lọc riêng tư áp dụng trước khi xếp hạng.

Hồ sơ nằm trong bản ghi sở thích mã hóa riêng của kho trên máy và không được đồng bộ lên GitHub. Tắt cá nhân hóa tạm ngừng cộng điểm và học mới. Đặt lại sở thích xóa điểm và liên kết chủ đề, giữ các mục yêu thích. Hiện chỉ Kỷ niệm dùng điểm này.

## Khám phá và lời kể · build 23

Trong Thư viện → Kỷ niệm, chọn **Chọn ngày** để mở Cỗ máy thời gian. Dùng hai mũi tên để chuyển giữa các ngày có ảnh. Chạm ngày để xem lịch. Danh sách xếp theo giờ chụp trên thiết bị và tách nhóm khi hai mục cách nhau ít nhất bốn giờ. Khu vực là ô tọa độ làm tròn, số thứ tự chỉ áp dụng trong ngày. Tên người đến từ các nhóm đã xác nhận.

Chạm nút ghi chú bên cạnh ảnh để thêm hoặc sửa lời kể. Xóa hết nội dung rồi lưu để bỏ lời kể. Bản ghi daybook/v1 mã hóa trong kho Drift cục bộ, gắn với mã ảnh của máy. Lời kể chưa đồng bộ hoặc xuất riêng. Khóa khôi phục của kho GitHub không thể khôi phục lời kể khi mất dữ liệu trên máy.

**Khám phá** xuất hiện khi có kết quả. Ứng dụng chạy phân tích trong isolate sau lượt quét Kỷ niệm. Ảnh bị loại theo chính sách riêng tư, ảnh không có ngày hợp lệ và ảnh trong tương lai không được dùng.

- Sắp đến ngày gom từ ba mục trùng ngày và tháng trong bảy ngày kế tiếp.
- Nơi từng đến chọn ảnh đại diện từ ít nhất ba năm trong cùng ô vị trí gần đúng.
- Ngày ấy và bây giờ gợi ý tối đa 24 cặp cách nhau từ 365 ngày, có dấu vân tay hình ảnh gần nhau và cùng ô vị trí hoặc chung nhãn. Đây là gợi ý tương tự về bố cục, có thể bỏ sót hoặc ghép nhầm.
- Phim ngắn chọn tối đa 30 ảnh theo tháng và năm. Mở câu chuyện rồi chọn menu → Xuất video trên iOS. Bản MP4 xuất ra ngoài kho có thể đọc được bằng trình phát thông thường.

Bốn nhóm này và lời kể được giữ trên máy. Chưa có phim dài có lời thuyết minh, nhạc, chuyển giao di sản, chia sẻ khóa, bản đồ hay tác vụ khám phá liên tục khi ứng dụng đóng.
