# KCV Adaptive Intelligence V3 · Bản thử nghiệm

## Sử dụng

Trên điện thoại, bật Kỷ niệm rồi chờ đọc xong thư viện. Mở biểu tượng tìm kiếm trong Kỷ niệm. Thử “Ảnh biển năm ngoái”, màu sắc, tên nhóm người đã đặt hoặc một năm. Chạm ảnh để xem nguồn. Chọn biểu tượng mũ tốt nghiệp để nhập tên khái niệm và xác nhận ảnh thuộc hoặc không thuộc nhóm. Dùng nút hoàn tác để bỏ lần dạy gần nhất. Thùng rác xóa toàn bộ phản hồi trong trợ lý. Các thao tác này giữ nguyên ảnh và các nhãn đã sửa bên ngoài trợ lý.

## Kiến trúc và phạm vi

1. Local Photo AI cung cấp nhãn Vision, điểm và các chỉnh sửa đã có. Ảnh thu nhỏ 32 × 32 cung cấp biểu đồ bảy nhóm màu. Văn bản đi qua từ điển Việt và Anh, ánh xạ vào cùng không gian khái niệm thưa. Chưa có encoder ảnh và văn bản học chung kiểu CLIP. Không đóng gói thêm model ngoài.
2. Memories AI cung cấp mã ảnh, thời gian, vị trí gần đúng, người đã xác nhận, sự kiện và chính sách ẩn. PhotoGraph tạo danh sách kề trong RAM sau bộ lọc quyền riêng tư. Truy vấn chạy trong isolate, tái tạo đồ thị mỗi lần. Khoảng cách từ 4 giờ mở nhóm thời gian mới. Cặp nhãn đầu liên tiếp xuất hiện ít nhất ba lần được đếm nội bộ. Chưa dùng quy luật này để gợi ý album.
3. Bộ lập truy vấn hỗ trợ một chủ đề hoặc người, kèm năm. Có thể chỉ nhập năm. Trợ lý trả số mục phù hợp, ngày và ảnh bằng chứng. Điểm xếp hạng không phải xác suất. Câu hỏi mở, địa danh bằng lời và quan hệ gia đình chưa được hỗ trợ. Không đủ dữ liệu thì trả trạng thái thiếu bằng chứng.
4. Learning Engine dùng yêu thích cho Kỷ niệm. Trợ lý dùng mẫu dương và âm riêng theo khái niệm, tối đa tám tâm mỗi phía, độ tương đồng cosine và ngưỡng 0,72. Chỉnh sửa hashtag có ưu tiên cao hơn phản hồi trợ lý. Không dùng gợi ý làm mẫu huấn luyện. Vị trí, nhóm thời gian hoặc người chung chỉ cộng điểm sau khi đạt ngưỡng. Với ít nhất sáu mẫu gồm cả mẫu âm, đánh giá lần lượt loại từng mẫu ra trên tối đa 64 mẫu. Nếu có ít nhất ba dự đoán dương, dùng độ chính xác làm trơn để giảm điểm. Đây là hiệu chỉnh cục bộ sơ bộ. Chưa có đánh giá độc lập với ảnh thật.

## Dữ liệu và bảo mật

Drift schema 1 giữ nguyên. Kho entries có khóa dẫn xuất riêng từng kho và mã hóa xác thực từng giá trị. quality/2 thêm màu, không ghi đè quality/1. Lần đầu phải đọc lại thumbnail, sau đó dùng checkpoint. adaptive/v1 chứa phiên bản kcv-concepts-1 cùng lịch sử xác nhận. Xóa lịch sử sẽ ghi danh sách rỗng, không bảo đảm xóa vật lý các trang SQLite cũ. Tìm kiếm không ghi câu hỏi vào lịch sử. Đồ thị, vector và phản hồi trợ lý không có đường truyền GitHub. Không suy luận tên người từ khuôn mặt. Chỉ mục chất lượng cục bộ của Memories có thể tồn tại cho mục đã ẩn, bộ lọc loại mục này trước khi lập đồ thị và học.

Bản này dùng bản ghi phiên bản hóa và chỉ mục trong RAM. Chưa tạo 15 bảng riêng theo BRD, chưa có registry chuyển phiên bản model, hàng đợi riêng, đồ thị tăng dần bền vững hoặc phục hồi toàn bộ phiên bản tri thức. Chưa nối phản hồi chỉnh album vào mọi bộ máy. Chưa có truy vấn V3 trên web và desktop. Các bản đó giữ trình đọc cũ.

## Đánh giá tái lập

Chạy `dart tool/adaptive_benchmark.dart` trên Mac. Một lượt đo khi build song song. Mẫu tổng hợp theo chu kỳ, 10% thuộc nhóm đích, có mẫu nhiễu giống nhau và mẫu bị thiếu nhãn. Dạy một ảnh “nghỉ dưỡng”, loại nó khỏi kết quả đánh giá. Trước khi dạy, tìm theo chữ trả 0 ở cả ba cỡ. Thời gian cũ bao gồm tạo chuỗi tìm kiếm. Thời gian mới tách dựng đồ thị và truy vấn. Không dùng hai số này để kết luận tốc độ trên thiết bị.

| Bản ghi | Cũ ms | Dựng ms | Hỏi ms | Đúng | Nhầm | Bỏ sót |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1.000 | 441 | 44 | 44 | 89 | 10 | 10 |
| 10.000 | 1.050 | 167 | 36 | 899 | 100 | 100 |
| 50.000 | 5.766 | 691 | 251 | 4.499 | 500 | 500 |

Dữ liệu thử không đại diện cho ảnh thực tế. Chưa tính chi phí giải mã, truyền isolate, RAM đỉnh, pin, quá trình phân loại Vision hoặc độ chính xác trên một tập ảnh độc lập. Không dùng kết quả này để xác nhận toàn bộ tiêu chí V3.

## Xác minh

Flutter Analyze sạch. 62 kiểm thử qua, gồm tìm kiếm, học từ phản hồi, bộ lọc, mã hóa, sao lưu, khôi phục và Kỷ niệm. Build thành công iOS release 22, Android debug, macOS debug và web release. Chưa thử giao diện trợ lý trên thiết bị thật.
