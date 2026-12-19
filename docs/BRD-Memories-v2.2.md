# BUSINESS REQUIREMENTS DOCUMENT
# KCT VAULT – AI MEMORIES ENGINE

**Version: 2.2**
**Module: KCV Local AI Memories Engine**
**Base project: KCT Vault**
**Framework: Flutter + Dart**
**Architecture: Local-first, Privacy-first, Backendless**

---

# 1. Mục tiêu nghiệp vụ

Xây dựng bộ máy AI local có khả năng tự động khai thác thư viện ảnh và video cá nhân để tạo ra những câu chuyện, dòng thời gian và kỷ niệm có ý nghĩa đối với người dùng.

Ứng dụng không chỉ thực hiện chức năng lưu trữ và sao lưu dữ liệu mà còn chủ động giúp người dùng khám phá lại những khoảnh khắc trong quá khứ.

Hệ thống phải hoạt động tương tự các nhóm tính năng Memories, Featured Memories, Highlight Videos và Recap của những ứng dụng quản lý ảnh hiện đại.

## 1.1. Mục tiêu chính

- Tự động phát hiện những kỷ niệm đáng nhớ.
- Tự động nhóm ảnh theo sự kiện.
- Tự động tạo dòng thời gian.
- Tự động lựa chọn ảnh đẹp.
- Tự động tạo tiêu đề kỷ niệm.
- Tự động tạo câu chuyện bằng ảnh.
- Tự động ghép ảnh và video thành slideshow.
- Tự động tạo video có hiệu ứng và nhạc nền.
- Tự động gửi thông báo gợi nhắc kỷ niệm.
- Tổng kết tuần, tháng và năm.
- Nhận diện sự thay đổi theo thời gian.
- Cá nhân hóa dựa trên phản hồi người dùng.
- Hoạt động hoàn toàn bằng AI local.
- Không sử dụng API AI trả phí.
- Không gửi ảnh hoặc thông tin cá nhân đến dịch vụ AI bên ngoài.

---

# 2. Phạm vi và ràng buộc

## 2.1. Công nghệ bắt buộc

- Flutter.
- Dart.
- Một codebase dùng chung.
- Android.
- iOS.
- Web.
- macOS.
- Windows.
- Linux.
- GitHub Private Repository.
- KCV Binary.
- AES-256-GCM.
- Local AI Inference.
- Local Database.
- Không backend riêng.
- Không WebView trên mobile.

## 2.2. Tích hợp hệ thống hiện tại

Module Memories phải tái sử dụng dữ liệu từ KCV Local Photo AI Engine trong BRD v2.1:

- Image Classification.
- Object Detection.
- Image Embedding.
- Face Detection.
- Face Clustering.
- Hashtag Engine.
- Semantic Search.
- Smart Albums.
- OCR nếu đã được triển khai.
- EXIF Metadata.
- GPS Metadata.
- Photo Quality Analysis.

Không xây dựng lại những module đã có nếu có thể tái sử dụng.

Không thay đổi định dạng KCV hiện tại nếu không thực sự cần thiết.

Không làm gián đoạn chức năng Gallery, Backup, Restore và GitHub Sync.

---

# 3. Kiến trúc tổng thể

    Local Photos / Encrypted Vault
                 |
                 v
         Local Photo AI Engine
                 |
                 v
          Photo Intelligence Index
                 |
                 v
          Memories AI Engine
                 |
        +--------+--------+
        |        |        |
      Event    People   Timeline
      Engine   Engine    Engine
        |        |        |
        +--------+--------+
                 |
          Memory Candidate
                 |
          Privacy Filtering
                 |
          Quality Ranking
                 |
          Story Generator
                 |
          Memory Scheduler
                 |
        +--------+--------+
        |        |        |
      Stories  Videos  Notifications

Toàn bộ quá trình xử lý diễn ra trên thiết bị.

Dữ liệu kỷ niệm cần đồng bộ giữa các thiết bị phải được mã hóa trước khi upload GitHub.

---

# 4. Các loại kỷ niệm

| ID | Memory Type | Mô tả |
|---|---|---|
| MEM-01 | On This Day | Ngày này năm trước |
| MEM-02 | Weekly Highlights | Khoảnh khắc nổi bật trong tuần |
| MEM-03 | Monthly Recap | Tổng kết tháng |
| MEM-04 | Yearly Recap | Tổng kết năm |
| MEM-05 | People Memories | Kỷ niệm với một người |
| MEM-06 | Group Memories | Kỷ niệm của một nhóm người |
| MEM-07 | Trip Memories | Kỷ niệm chuyến đi |
| MEM-08 | Place Memories | Kỷ niệm tại một địa điểm |
| MEM-09 | Then and Now | Ngày ấy và bây giờ |
| MEM-10 | Growth Timeline | Hành trình trưởng thành |
| MEM-11 | Pet Memories | Kỷ niệm với thú cưng |
| MEM-12 | Food Memories | Những khoảnh khắc ẩm thực |
| MEM-13 | Nature Memories | Thiên nhiên và phong cảnh |
| MEM-14 | Birthday Memories | Kỷ niệm sinh nhật |
| MEM-15 | Holiday Memories | Kỷ niệm ngày lễ |
| MEM-16 | Event Memories | Kỷ niệm một sự kiện |
| MEM-17 | Forgotten Moments | Những ảnh lâu chưa xem |
| MEM-18 | Best Photos | Những bức ảnh đẹp |
| MEM-19 | Similar Moments | Khoảnh khắc tương đồng |
| MEM-20 | Custom Memories | Kỷ niệm do người dùng tạo |
| MEM-21 | Seasonal Memories | Kỷ niệm theo mùa |
| MEM-22 | Activity Memories | Kỷ niệm theo hoạt động |
| MEM-23 | Relationship Timeline | Hành trình của những người thường xuất hiện cùng nhau |
| MEM-24 | Place Revisited | Những lần quay lại một địa điểm |

Không bắt buộc tạo tất cả loại kỷ niệm nếu dữ liệu không đủ hoặc người dùng đã tắt loại tương ứng.

---

# 5. Yêu cầu nghiệp vụ chi tiết

## BR-MEM-001 – Photo Intelligence Index

**Priority: P0**

Xây dựng chỉ mục thông minh cho toàn bộ ảnh và video mà ứng dụng được phép truy cập.

Mỗi Media Asset có thể chứa:

- Asset ID.
- Capture Timestamp.
- Timestamp Confidence.
- Timezone.
- GPS.
- Location Group.
- Face Group IDs.
- Object Labels.
- Scene Labels.
- Hashtags.
- Image Embedding.
- Perceptual Hash.
- Quality Score.
- Favorite Status.
- View Count.
- Last Viewed Time.
- Event ID.
- AI Model Version.
- Privacy Status.
- Local Availability.
- Cloud Availability.

### Quy tắc

- Không yêu cầu phân tích lại toàn bộ ảnh sau mỗi lần mở app.
- Hỗ trợ incremental indexing.
- Chỉ phân tích lại khi ảnh thay đổi hoặc model được nâng cấp.
- Không sử dụng ngày upload thay cho ngày chụp nếu không có căn cứ.
- Nếu không xác định được ngày chụp, phải đánh dấu độ tin cậy thấp.
- Không tải toàn bộ ảnh gốc từ GitHub chỉ để tạo Memories.
- Ưu tiên metadata và AI index đã có.
- Chỉ tải thumbnail hoặc ảnh cần thiết theo nhu cầu.
- Không gửi dữ liệu AI index ra ngoài thiết bị dưới dạng plaintext.

## BR-MEM-002 – On This Day Engine

**Priority: P0**

Tự động tìm kiếm ảnh và video được chụp vào cùng ngày trong các năm trước.

### Quy trình

1. Xác định ngày hiện tại theo múi giờ người dùng.
2. Tìm ảnh cùng ngày trong các năm trước.
3. Loại bỏ ảnh không phù hợp.
4. Loại bỏ ảnh gần trùng lặp.
5. Xếp hạng chất lượng.
6. Phân nhóm theo năm hoặc sự kiện.
7. Tạo Memory Story.
8. Lên lịch thông báo nếu đủ điều kiện.

### Tiêu đề mẫu

- Ngày này 1 năm trước.
- Ngày này 3 năm trước.
- Ngày này 5 năm trước.
- Một ngày đáng nhớ của năm 2022.
- Nhìn lại những khoảnh khắc ngày này.

### Business Rules

- Không tạo Memory nếu không có đủ nội dung phù hợp.
- Số lượng ảnh đề xuất: tối thiểu 3, tối đa 30.
- Cho phép cấu hình khoảng thời gian mở rộng ±1 ngày.
- Không hiển thị cùng một Memory nhiều lần trong ngày.
- Xử lý chính xác năm nhuận và thay đổi múi giờ.
- Không tạo kỷ niệm sai ngày khi metadata thiếu tin cậy.

## BR-MEM-003 – Event Detection Engine

**Priority: P0**

AI phải tự động nhận diện các nhóm ảnh thuộc cùng một sự kiện mà không yêu cầu người dùng tạo album trước.

### Dữ liệu phân tích

- Khoảng cách thời gian giữa các ảnh.
- Khoảng cách địa lý.
- Khuôn mặt xuất hiện.
- Nội dung ảnh.
- Hashtag.
- Image Embedding.
- Scene Similarity.
- Chuỗi ảnh liên tiếp.

### Ví dụ

Một nhóm 150 ảnh được chụp trong ba ngày, có vị trí gần nhau, nhiều ảnh phong cảnh và cùng nhóm người có thể được nhận diện là một chuyến đi.

### Thuật toán đề xuất

- Temporal Clustering.
- Spatial Clustering.
- DBSCAN hoặc thuật toán tương đương.
- Cosine Similarity.
- Weighted Event Similarity.
- Hierarchical Event Grouping.

### Quy tắc

- Không chỉ dựa vào thời gian.
- Không chỉ dựa vào GPS.
- Hỗ trợ ảnh không có GPS.
- Không tự khẳng định tên sự kiện nếu thiếu dữ liệu.
- Cho phép người dùng hợp nhất hoặc tách sự kiện.
- Giữ lại sự điều chỉnh của người dùng khi chạy AI lại.

## BR-MEM-004 – Trip Memories

**Priority: P1**

Tự động phát hiện những chuyến đi dựa trên thời gian, vị trí và nội dung ảnh.

### Chức năng

- Phát hiện khoảng thời gian di chuyển.
- Nhóm ảnh theo chuyến đi.
- Xác định ngày bắt đầu và kết thúc.
- Phân nhóm các địa điểm trong chuyến đi.
- Tạo timeline theo từng ngày.
- Tạo ảnh bìa.
- Tạo slideshow.
- Tạo bản đồ hành trình nếu đủ GPS.

### Ví dụ tiêu đề

- Ba ngày ở Đà Lạt.
- Những ngày bên biển.
- Chuyến đi mùa hè.
- Hành trình tháng 12.
- Những nơi đã đi qua.

Tên địa điểm chỉ được sử dụng khi có metadata đáng tin cậy hoặc dữ liệu địa danh offline phù hợp.

Không gửi GPS cá nhân đến dịch vụ geocoding bên ngoài mặc định.

## BR-MEM-005 – People Memories

**Priority: P1**

Sử dụng Face Clustering từ Local Photo AI Engine để tạo kỷ niệm theo người.

### Chức năng

- Nhóm ảnh theo Person ID.
- Tìm ảnh của một người qua nhiều năm.
- Tìm ảnh nhiều người cùng xuất hiện.
- Tạo timeline theo người.
- Tạo album kỷ niệm.
- Tạo slideshow theo nhóm người.
- Hỗ trợ người dùng đặt tên.

### Quy tắc

- Không tự suy luận danh tính thật.
- Không tự suy luận quan hệ gia đình hoặc tình cảm.
- Chỉ sử dụng tên và quan hệ do người dùng xác nhận.
- Không tự phân loại cảm xúc hoặc tính cách từ khuôn mặt.
- Không sử dụng dịch vụ nhận diện khuôn mặt bên ngoài.
- Người dùng có thể loại trừ bất kỳ Person ID nào khỏi Memories.

## BR-MEM-006 – Growth Timeline

**Priority: P1**

Tạo dòng thời gian thay đổi của một người, thú cưng, địa điểm hoặc đối tượng qua nhiều giai đoạn.

### Chức năng

- Chọn ảnh đại diện theo tháng.
- Chọn ảnh đại diện theo năm.
- Sắp xếp theo thời gian.
- Tạo chế độ xem trước và sau.
- Tạo video timeline.
- Cho phép người dùng chọn mốc thời gian.

### Ví dụ

- Hành trình từ năm 2020 đến 2026.
- Những khoảnh khắc qua từng năm.
- Ngày ấy và bây giờ.
- Sáu năm cùng nhau.

Không tự ước lượng tuổi hoặc các thông tin nhạy cảm của người trong ảnh.

## BR-MEM-007 – Photo Quality Engine

**Priority: P0**

AI phải có khả năng xếp hạng ảnh để lựa chọn nội dung tốt cho Memories.

### Tiêu chí đánh giá

- Độ sắc nét.
- Độ sáng.
- Độ tương phản.
- Độ phân giải.
- Mức độ nhòe.
- Mức độ phơi sáng.
- Bố cục.
- Tính đa dạng.
- Mức độ trùng lặp.
- Trạng thái yêu thích.
- Phản hồi của người dùng.
- Mức độ liên quan đến chủ đề.

### Quy tắc

- Không xóa ảnh chất lượng thấp.
- Không đánh giá giá trị con người dựa trên ngoại hình.
- Không ưu tiên ảnh chỉ vì có nhiều khuôn mặt.
- Không loại bỏ tuyệt đối ảnh cũ có độ phân giải thấp.
- Cho phép ảnh có giá trị kỷ niệm được ưu tiên hơn chất lượng kỹ thuật.
- Ưu tiên ảnh do người dùng đánh dấu yêu thích.

### Kết quả

Quality Score từ 0 đến 100.

Điểm chất lượng chỉ phục vụ xếp hạng nội bộ.

## BR-MEM-008 – Duplicate and Diversity Engine

**Priority: P0**

Không tạo Memories chứa nhiều ảnh gần như giống nhau.

### Thuật toán

- Exact Hash.
- Perceptual Hash.
- Image Embedding Similarity.
- Burst Photo Detection.
- Temporal Similarity.

### Quy tắc

- Với một nhóm ảnh chụp liên tiếp, ưu tiên chọn ảnh tốt nhất.
- Cho phép nhiều ảnh tương tự nếu chúng thể hiện diễn biến có ý nghĩa.
- Đảm bảo đa dạng góc chụp.
- Đảm bảo đa dạng thời điểm.
- Đảm bảo đa dạng nội dung.
- Không xóa file gốc.
- Không thay đổi album người dùng.

## BR-MEM-009 – Memory Ranking Engine

**Priority: P0**

Xếp hạng các Memory Candidate để xác định kỷ niệm nào nên xuất hiện trên trang chủ.

### Thành phần điểm đề xuất

| Thành phần | Trọng số |
|---|---:|
| Anniversary Relevance | 20% |
| Photo Quality | 15% |
| Favorite Preference | 15% |
| Event Coherence | 15% |
| People Preference | 10% |
| Diversity | 10% |
| Novelty | 10% |
| User Feedback | 5% |

### Công thức

    MemoryScore =
        AnniversaryScore * 0.20
      + QualityScore * 0.15
      + FavoriteScore * 0.15
      + EventScore * 0.15
      + PeopleScore * 0.10
      + DiversityScore * 0.10
      + NoveltyScore * 0.10
      + FeedbackScore * 0.05

Tất cả điểm thành phần được chuẩn hóa về khoảng 0–100.

### Quy tắc

- Privacy Filter là điều kiện bắt buộc trước khi xếp hạng.
- Nội dung bị người dùng loại trừ không được xuất hiện dù điểm cao.
- Giảm điểm đối với Memories đã xem nhiều lần.
- Giảm điểm đối với nội dung mới được thông báo.
- Trọng số có thể cấu hình.
- Không cần huấn luyện LLM để thực hiện ranking.

## BR-MEM-010 – Story Title Generator

**Priority: P0**

Tự động tạo tiêu đề tự nhiên cho từng Memory.

### Input

- Memory Type.
- Date Range.
- Confirmed Location.
- Confirmed Person Names.
- Dominant Hashtags.
- Event Labels.
- Number of Photos.
- User Language.

### Output

- Title.
- Subtitle.
- Short Description.
- Cover Image Reference.
- Title Confidence.

### Ví dụ

    Title: Những ngày bên biển
    Subtitle: Tháng 7 năm 2023
    Description: 24 khoảnh khắc trong 3 ngày

    Title: Ngày này 5 năm trước
    Subtitle: 19 tháng 12 năm 2021

    Title: Một năm qua những bức ảnh
    Subtitle: Những khoảnh khắc nổi bật năm 2026

### Yêu cầu

- Hỗ trợ tiếng Việt và tiếng Anh.
- Sử dụng template engine có nhiều biến thể.
- Không lặp lại một mẫu tiêu đề liên tục.
- Không tự bịa tên địa điểm.
- Không tự bịa tên người.
- Không tự khẳng định cảm xúc của người trong ảnh.
- Cho phép người dùng sửa tiêu đề.
- Không ghi đè tiêu đề do người dùng sửa.

Có thể bổ sung small local language model trong tương lai nhưng không bắt buộc cho MVP.

## BR-MEM-011 – Story Composer

**Priority: P0**

Tự động biên tập ảnh và video thành câu chuyện có trình tự.

### Các thành phần

- Cover.
- Opening.
- Main Sequence.
- Highlight.
- Closing.

### Thuật toán sắp xếp

- Ưu tiên trình tự thời gian.
- Chọn ảnh mở đầu có khả năng giới thiệu chủ đề.
- Chọn ảnh nổi bật làm điểm nhấn.
- Hạn chế ảnh trùng.
- Chọn ảnh kết thúc phù hợp.
- Không thay đổi thứ tự thời gian trong các câu chuyện yêu cầu chronology chính xác.

### Chế độ

- Chronological.
- Event-based.
- People-based.
- Best Moments.
- Then and Now.
- User Custom Order.

## BR-MEM-012 – Memories Story Viewer

**Priority: P0**

Xây dựng trình xem kỷ niệm toàn màn hình tương tự trải nghiệm Stories.

### Chức năng

- Hiển thị ảnh toàn màn hình.
- Hiển thị thanh tiến trình.
- Tự động chuyển ảnh.
- Tap để chuyển ảnh.
- Swipe để chuyển Memory.
- Long press để tạm dừng.
- Play/Pause.
- Bật/tắt âm thanh.
- Hiển thị ngày chụp.
- Hiển thị địa điểm nếu có.
- Xem ảnh gốc.
- Thêm vào yêu thích.
- Ẩn ảnh khỏi Memory.
- Lưu Memory.
- Chỉnh sửa Memory.
- Xóa Memory.
- Thoát về Gallery.

### Quy tắc

- Không tự tải toàn bộ thư viện cloud.
- Prefetch số lượng ảnh nhỏ.
- Ưu tiên ảnh local.
- Có loading state khi ảnh cloud đang tải.
- Có placeholder khi ảnh không khả dụng.
- Không phát dữ liệu chưa xác thực mã hóa.

## BR-MEM-013 – Automatic Slideshow Engine

**Priority: P1**

Tự động tạo slideshow từ Memory Story.

### Hiệu ứng

- Crossfade.
- Fade to Black.
- Slide.
- Slow Zoom.
- Pan.
- Ken Burns.
- Gentle Parallax nếu nền tảng hỗ trợ.

### Cấu hình

- Thời gian hiển thị mỗi ảnh: 2–5 giây.
- Transition Duration: 300–800 ms.
- Tốc độ phát có thể điều chỉnh.
- Hỗ trợ ảnh ngang và ảnh dọc.
- Hỗ trợ video clip ngắn.
- Tự động điều chỉnh vùng crop.
- Không crop mất khuôn mặt nếu có thể tránh.

### Template

- Classic.
- Minimal.
- Travel.
- Family.
- Nostalgia.
- Birthday.
- Cinematic.
- Year in Review.

Slideshow có thể phát trực tiếp từ timeline mà không cần render thành file video trước.

## BR-MEM-014 – Highlight Video Generator

**Priority: P1**

Cho phép tạo video từ Memory Story.

### Chức năng

- Tự động chọn ảnh.
- Tự động chọn đoạn video.
- Tự động tạo timeline.
- Tự động thêm hiệu ứng.
- Tự động thêm tiêu đề.
- Tự động thêm ngày tháng.
- Tự động ghép nhạc nền.
- Preview trước khi xuất.
- Chỉnh sửa thứ tự ảnh.
- Thay đổi template.
- Thay đổi nhạc nền.
- Thay đổi thời lượng.
- Export Video.

### Tỷ lệ khung hình

- 9:16.
- 16:9.
- 1:1.
- 4:5.

### Chất lượng xuất

- 720p.
- 1080p.
- 4K nếu thiết bị hỗ trợ.

### Định dạng ưu tiên

- MP4.
- H.264.
- AAC.

### Quy tắc

- Render video trên thiết bị.
- Không gửi ảnh đến dịch vụ render cloud.
- Không ghi đè ảnh hoặc video gốc.
- Hiển thị tiến độ render thực tế.
- Cho phép hủy render.
- Dọn file tạm sau khi hoàn thành.
- Kiểm tra dung lượng trước khi render.
- Chỉ cung cấp độ phân giải và codec nền tảng thực sự hỗ trợ.

Nếu Web hoặc một nền tảng chưa hỗ trợ export video, vẫn phải hỗ trợ phát slideshow và thông báo rõ giới hạn.

## BR-MEM-015 – Music Selection Engine

**Priority: P2**

Tự động chọn nhạc nền phù hợp với loại Memory.

### Nhóm nhạc

- Nostalgic.
- Peaceful.
- Travel.
- Happy.
- Cinematic.
- Acoustic.
- Piano.
- Celebration.

### Quy tắc

- Chỉ sử dụng nhạc có quyền sử dụng phù hợp.
- Hỗ trợ nhạc đi kèm ứng dụng.
- Hỗ trợ người dùng chọn nhạc local.
- Không tự tải nhạc có bản quyền từ Internet.
- Không yêu cầu API AI tạo nhạc.
- Không tự phát nhạc khi mở Gallery.
- Ghi nhớ thiết lập âm thanh của người dùng.

## BR-MEM-016 – Monthly and Yearly Recap

**Priority: P1**

Tự động tổng hợp các khoảnh khắc nổi bật theo tháng và năm.

### Nội dung

- Tổng số ảnh.
- Tổng số video.
- Những ngày có nhiều ảnh.
- Những địa điểm đã ghi nhận.
- Những người thường xuất hiện.
- Những sự kiện nổi bật.
- Những chủ đề phổ biến.
- Những ảnh được yêu thích.
- Những khoảnh khắc đại diện theo tháng.

### Output

- Monthly Story.
- Yearly Story.
- Interactive Timeline.
- Highlight Video.
- Recap Statistics.

### Quy tắc

- Thống kê phải dựa trên dữ liệu thực tế.
- Không suy diễn hoạt động không được ghi nhận.
- Không tạo số liệu giả.
- Không bắt buộc mỗi tháng phải có ảnh.
- Không hiển thị thông tin nhạy cảm đã bị loại trừ.

## BR-MEM-017 – Forgotten Moments

**Priority: P1**

Khám phá lại những ảnh hoặc sự kiện lâu chưa được người dùng xem.

### Điều kiện đề xuất

- Ảnh được chụp ít nhất 6 tháng trước.
- Không xuất hiện trong Memories gần đây.
- Có mức độ liên quan đủ cao.
- Không thuộc danh sách loại trừ.
- Có chất lượng hoặc giá trị nội dung phù hợp.

Không xem việc người dùng chưa mở ảnh là bằng chứng họ đã quên kỷ niệm đó.

## BR-MEM-018 – Notification Engine

**Priority: P0**

Tự động tạo thông báo local để gợi nhắc kỷ niệm.

### Ví dụ thông báo

- Ngày này 3 năm trước.
- Bạn có một kỷ niệm để xem lại.
- Những khoảnh khắc tháng trước đang chờ bạn.
- Cùng nhìn lại một năm qua.
- Một chuyến đi đáng nhớ.

### Cấu hình

- Enable Memories Notifications.
- On This Day Notifications.
- Weekly Recap.
- Monthly Recap.
- Yearly Recap.
- Notification Time.
- Quiet Hours.
- Notification Frequency.
- Hide Notification Preview.

### Mặc định đề xuất

- Không quá một thông báo mỗi ngày.
- Không quá ba thông báo mỗi tuần.
- Khung giờ gợi ý: 09:00–20:00.
- Không gửi trong Quiet Hours.
- Không gửi nếu không có Memory phù hợp.

### Quy tắc

- Yêu cầu quyền thông báo trước khi kích hoạt.
- Sử dụng Local Notifications.
- Không yêu cầu Firebase Cloud Messaging.
- Không yêu cầu notification server.
- Không hiển thị tên người hoặc ảnh nhạy cảm trên màn hình khóa mặc định.
- Deep link phải mở đúng Memory.
- Nếu Vault đang khóa, yêu cầu mở khóa trước khi xem.
- Hủy thông báo khi Memory bị xóa hoặc bị loại trừ.
- Không gửi lại thông báo đã gửi.
- Xử lý thay đổi timezone.
- Xử lý thay đổi ngày hệ thống.

## BR-MEM-019 – Memory Scheduler

**Priority: P0**

Xây dựng bộ lập lịch tạo Memories.

### Trigger

- Khi ứng dụng được mở.
- Khi thư viện có ảnh mới.
- Khi AI indexing hoàn thành.
- Khi chuyển sang ngày mới.
- Khi chuyển sang tháng mới.
- Khi chuyển sang năm mới.
- Khi hệ điều hành cấp thời gian chạy nền.
- Khi người dùng chọn Generate Memories Now.

### Chiến lược

- Tạo trước các Memory Candidate trong 7 ngày tiếp theo.
- Lưu Memory Candidate vào local database.
- Lên lịch thông báo local cho các Memory đã sẵn sàng.
- Cập nhật lịch khi ứng dụng được mở lại.
- Không chạy lại toàn bộ AI mỗi ngày.

### Ràng buộc

iOS không đảm bảo background task được thực thi đúng thời điểm yêu cầu.

Do đó phải ưu tiên cơ chế tạo trước Memories và lập lịch local notification.

Không được cam kết AI chạy liên tục khi app đã bị đóng.

## BR-MEM-020 – Privacy and Sensitive Memories

**Priority: P0**

Người dùng phải có toàn quyền kiểm soát nội dung được gợi nhắc.

### Chức năng

- Hide Person.
- Hide Date Range.
- Hide Specific Photo.
- Hide Event.
- Hide Location.
- Hide Memory Type.
- Disable All Memories.
- Disable Notifications.
- Hide Locked Assets.
- Reset Memory Preferences.

### Quy tắc

- Ảnh ẩn không được xuất hiện trong Memories.
- Ảnh trong album bảo mật không được sử dụng mặc định.
- Người bị loại trừ không được xuất hiện trong Memory tự động.
- Khoảng thời gian bị loại trừ không được sử dụng.
- Không đưa nội dung đã loại trừ vào video tự động.
- Không gửi notification liên quan nội dung bị loại trừ.
- Áp dụng bộ lọc tại thời điểm tạo, lập lịch và hiển thị Memory.
- Khi người dùng thay đổi quyền riêng tư, phải cập nhật Memory đã tạo và thông báo đang chờ.

Không sử dụng AI để tự suy luận rằng một người hoặc sự kiện là đau buồn, nhạy cảm hay không mong muốn.

Quyết định loại trừ thuộc về người dùng.

## BR-MEM-021 – Local Learning Engine

**Priority: P1**

AI phải cải thiện khả năng lựa chọn Memories dựa trên phản hồi của người dùng.

### Feedback Events

- Memory Opened.
- Memory Completed.
- Memory Skipped.
- Memory Dismissed.
- Memory Liked.
- Memory Saved.
- Memory Edited.
- Photo Removed.
- Person Hidden.
- Topic Preferred.
- Notification Disabled.

### Cơ chế học

- Preference Weight Adjustment.
- Exponential Moving Average.
- Topic Preference Profile.
- People Preference Profile.
- Recency Decay.
- Contextual Ranking.

### Quy tắc

- Không cần retrain neural network cho mỗi phản hồi.
- Không sử dụng cloud training.
- Không gửi feedback ra ngoài thiết bị.
- Không sử dụng thời gian xem làm bằng chứng duy nhất về sở thích.
- Phản hồi trực tiếp có trọng số cao hơn tín hiệu gián tiếp.
- Cho phép người dùng reset dữ liệu cá nhân hóa.
- Không tự bật lại nội dung người dùng đã ẩn.

## BR-MEM-022 – Manual Memory Editor

**Priority: P1**

Cho phép người dùng chỉnh sửa Memories do AI tạo.

### Chức năng

- Đổi tiêu đề.
- Đổi ảnh bìa.
- Thêm ảnh.
- Xóa ảnh khỏi Memory.
- Thay đổi thứ tự.
- Chỉnh thời lượng.
- Thay đổi nhạc.
- Thay đổi hiệu ứng.
- Lưu thành album.
- Lưu thành Memory riêng.
- Xuất video.

### Quy tắc

- Chỉnh sửa Memory không thay đổi ảnh gốc.
- Không xóa file gốc khi xóa ảnh khỏi Memory.
- AI không ghi đè thay đổi thủ công.
- Memory do người dùng lưu phải được giữ ổn định.

## BR-MEM-023 – Encrypted Memories Sync

**Priority: P1**

Đồng bộ dữ liệu Memories giữa các thiết bị thông qua GitHub Private Repository hiện tại.

### Dữ liệu có thể đồng bộ

- Saved Memories.
- Memory Titles.
- Story Timeline.
- Asset References.
- User Preferences.
- Exclusion Rules.
- Favorite Memories.
- Manual Edits.

### Quy tắc

- Mã hóa bằng AES-256-GCM trước upload.
- Sử dụng KCV Binary.
- Không lưu tên người, địa điểm hoặc tiêu đề Memory dưới dạng plaintext.
- Không nhân bản ảnh gốc.
- Memory chỉ tham chiếu đến Media Asset ID.
- Không tự động upload video đã render nếu người dùng chưa chọn.
- Không tạo commit khi dữ liệu không thay đổi.
- Hỗ trợ revision và conflict resolution.
- Quy tắc loại trừ phải được ưu tiên khi xảy ra xung đột.
- Vector khuôn mặt mặc định vẫn chỉ lưu local theo BRD v2.1.

## BR-MEM-024 – Offline Mode

**Priority: P0**

Memories phải hoạt động khi không có Internet.

### Hỗ trợ offline

- Tạo Memory từ ảnh local.
- Tạo Memory từ AI index đã có.
- Xem ảnh local.
- Xem ảnh cloud đã cache.
- Phát slideshow.
- Chỉnh sửa Memory.
- Xếp hạng.
- Cá nhân hóa.
- Lập lịch thông báo.

Ảnh chỉ tồn tại trên GitHub và chưa được cache phải hiển thị trạng thái cần kết nối mạng.

Không giả lập ảnh hoặc trạng thái tải thành công.

---

# 6. Thuật toán xử lý Memories

## 6.1. Processing Pipeline

    1. Discover Assets
    2. Read Metadata
    3. Reuse Existing AI Analysis
    4. Incremental AI Inference
    5. Update Intelligence Index
    6. Detect Events
    7. Generate Memory Candidates
    8. Apply Privacy Rules
    9. Remove Duplicate Content
    10. Rank Photos
    11. Rank Memories
    12. Generate Titles
    13. Compose Stories
    14. Persist Memories
    15. Schedule Notifications
    16. Display Memories
    17. Collect User Feedback
    18. Update Preference Weights

## 6.2. Event Similarity

    EventSimilarity =
        TemporalSimilarity * 0.30
      + SpatialSimilarity * 0.25
      + SemanticSimilarity * 0.25
      + PeopleSimilarity * 0.15
      + TagSimilarity * 0.05

Nếu một nguồn dữ liệu không khả dụng, phải chuẩn hóa lại trọng số của các thành phần còn lại.

Không được xem GPS bị thiếu là vị trí giống nhau.

## 6.3. Photo Ranking

    PhotoScore =
        TechnicalQuality * 0.30
      + ThemeRelevance * 0.25
      + UserFavorite * 0.20
      + ContentDiversity * 0.15
      + UserPreference * 0.10

Các công thức trên là baseline có thể cấu hình.

Phải benchmark và điều chỉnh bằng dataset thử nghiệm trước khi sử dụng làm cấu hình production.

## 6.4. Memory Lifecycle

    CANDIDATE
        |
    VALIDATING
        |
    GENERATED
        |
    READY
        |
    SCHEDULED
        |
    FEATURED
        |
    VIEWED
        |
    ARCHIVED

Trạng thái bổ sung:

- FAILED.
- DISMISSED.
- HIDDEN.
- SAVED.
- EXPIRED.

Memory đã lưu thủ công không tự hết hạn.

---

# 7. Data Model

## 7.1. Table: memories

| Field | Type |
|---|---|
| id | TEXT PK |
| vault_id | TEXT |
| memory_type | TEXT |
| title | TEXT |
| subtitle | TEXT |
| description | TEXT |
| cover_asset_id | TEXT |
| start_at | INTEGER |
| end_at | INTEGER |
| score | REAL |
| confidence | REAL |
| status | TEXT |
| is_saved | BOOLEAN |
| is_user_edited | BOOLEAN |
| generation_version | INTEGER |
| revision | INTEGER |
| created_at | INTEGER |
| updated_at | INTEGER |
| last_viewed_at | INTEGER |

## 7.2. Table: memory_assets

| Field | Type |
|---|---|
| memory_id | TEXT FK |
| asset_id | TEXT FK |
| sequence_index | INTEGER |
| quality_score | REAL |
| relevance_score | REAL |
| display_duration_ms | INTEGER |
| transition_type | TEXT |
| crop_config | TEXT |
| is_user_selected | BOOLEAN |

## 7.3. Table: photo_events

| Field | Type |
|---|---|
| id | TEXT PK |
| vault_id | TEXT |
| event_type | TEXT |
| title | TEXT |
| start_at | INTEGER |
| end_at | INTEGER |
| location_group_id | TEXT |
| confidence | REAL |
| model_version | TEXT |
| is_user_edited | BOOLEAN |

## 7.4. Table: photo_event_assets

| Field | Type |
|---|---|
| event_id | TEXT FK |
| asset_id | TEXT FK |
| membership_score | REAL |

## 7.5. Table: photo_quality

| Field | Type |
|---|---|
| asset_id | TEXT PK |
| sharpness_score | REAL |
| exposure_score | REAL |
| composition_score | REAL |
| duplicate_group_id | TEXT |
| quality_score | REAL |
| model_version | TEXT |
| analyzed_at | INTEGER |

## 7.6. Table: memory_exclusions

| Field | Type |
|---|---|
| id | TEXT PK |
| exclusion_type | TEXT |
| reference_id | TEXT |
| start_at | INTEGER |
| end_at | INTEGER |
| enabled | BOOLEAN |
| revision | INTEGER |
| created_at | INTEGER |

Exclusion Type:

- PERSON.
- ASSET.
- DATE_RANGE.
- EVENT.
- LOCATION.
- MEMORY_TYPE.

## 7.7. Table: memory_feedback

| Field | Type |
|---|---|
| id | TEXT PK |
| memory_id | TEXT FK |
| feedback_type | TEXT |
| feedback_value | REAL |
| created_at | INTEGER |

## 7.8. Table: memory_preferences

| Field | Type |
|---|---|
| id | TEXT PK |
| preference_type | TEXT |
| reference_id | TEXT |
| weight | REAL |
| interaction_count | INTEGER |
| updated_at | INTEGER |

## 7.9. Table: memory_notifications

| Field | Type |
|---|---|
| id | TEXT PK |
| memory_id | TEXT FK |
| notification_id | INTEGER |
| scheduled_at | INTEGER |
| delivered_at | INTEGER |
| status | TEXT |
| deduplication_key | TEXT |

## 7.10. Table: memory_render_jobs

| Field | Type |
|---|---|
| id | TEXT PK |
| memory_id | TEXT FK |
| output_format | TEXT |
| aspect_ratio | TEXT |
| resolution | TEXT |
| progress | REAL |
| status | TEXT |
| output_path | TEXT |
| error_code | TEXT |
| created_at | INTEGER |

## 7.11. Table: memory_generation_jobs

| Field | Type |
|---|---|
| id | TEXT PK |
| job_type | TEXT |
| generation_version | INTEGER |
| cursor | TEXT |
| progress | REAL |
| status | TEXT |
| retry_count | INTEGER |
| updated_at | INTEGER |

## 7.12. Database Rules

- Sử dụng Drift và database adapter hiện tại.
- Không tạo database server.
- Có migration từ schema hiện tại.
- Có foreign key và index.
- Có transaction.
- Bảo vệ dữ liệu nhạy cảm local.
- Không lưu khóa mã hóa trong bảng nghiệp vụ.
- Không làm mất dữ liệu khi cập nhật app.
- Không ghi đè Memory do người dùng chỉnh sửa.
- Không tạo trùng Memory khi chạy lại job.

---

# 8. Kiến trúc source code

    lib/
    ├── core/
    │   ├── ai/
    │   │   └── existing_photo_ai/
    │   └── memories/
    │       ├── memories_engine.dart
    │       ├── candidate_generator.dart
    │       ├── anniversary_engine.dart
    │       ├── event_detector.dart
    │       ├── trip_detector.dart
    │       ├── people_memories_engine.dart
    │       ├── growth_timeline_engine.dart
    │       ├── quality_engine.dart
    │       ├── diversity_engine.dart
    │       ├── ranking_engine.dart
    │       ├── title_generator.dart
    │       ├── story_composer.dart
    │       ├── privacy_filter.dart
    │       ├── preference_engine.dart
    │       ├── recap_engine.dart
    │       └── memory_scheduler.dart
    ├── services/
    │   ├── memories/
    │   │   ├── memory_service.dart
    │   │   ├── memory_repository.dart
    │   │   ├── memory_sync_service.dart
    │   │   └── memory_job_service.dart
    │   ├── notification/
    │   └── video_render/
    ├── features/
    │   └── memories/
    │       ├── home/
    │       ├── viewer/
    │       ├── timeline/
    │       ├── editor/
    │       ├── recap/
    │       ├── saved/
    │       ├── people/
    │       ├── export/
    │       ├── settings/
    │       └── widgets/
    ├── database/
    │   ├── tables/
    │   ├── dao/
    │   └── migrations/
    └── platform/
        ├── notification_adapter/
        ├── background_task_adapter/
        └── video_render_adapter/

Cấu trúc trên mang tính định hướng.

AI Coding Agent phải kiểm tra source code thực tế trước khi tạo folder hoặc class mới, tránh tạo module trùng lặp.

---

# 9. Công nghệ triển khai

| Module | Công nghệ đề xuất |
|---|---|
| Business Logic | Dart |
| State Management | Riverpod hiện tại |
| Database | Drift + SQLite |
| Web Database | Drift WASM |
| Image Classification | Model local hiện tại |
| Face Clustering | Face Engine hiện tại |
| Semantic Analysis | Image Embedding hiện tại |
| Event Detection | Temporal/Spatial Clustering |
| Similarity | Cosine Similarity |
| Duplicate Detection | Perceptual Hash |
| Quality Analysis | Image Metrics + Optional Local Model |
| Title Generation | Rule-based Template Engine |
| Personalization | Local Preference Ranking |
| Slideshow | Flutter Animation |
| Notification | Local Notification Adapter |
| Background Tasks | Platform Scheduler |
| Video Rendering | Platform Media Encoder |
| Encryption | KCV AES-256-GCM hiện tại |

## 9.1. Platform Video Adapter

- Android: MediaCodec hoặc Media3 Transformer phù hợp.
- iOS: AVFoundation.
- macOS: AVFoundation.
- Windows: Media Foundation hoặc thư viện phù hợp.
- Linux: FFmpeg hoặc thư viện phù hợp.
- Web: WebCodecs hoặc cơ chế được trình duyệt hỗ trợ.

Phải kiểm tra giấy phép, khả năng build và tính tương thích trước khi chọn package.

Không phụ thuộc vào một package đã ngừng bảo trì nếu không có phương án thay thế.

## 9.2. Local AI Strategy

Ưu tiên kết hợp:

- Neural network cho nhận diện hình ảnh.
- Thuật toán thống kê cho phân nhóm.
- Rule Engine cho nghiệp vụ.
- Ranking Engine cho lựa chọn.
- Template Engine cho tiêu đề.
- Preference Engine cho cá nhân hóa.

Không bắt buộc sử dụng LLM lớn.

Không nhúng model hàng GB chỉ để tạo tiêu đề kỷ niệm.

---

# 10. UI/UX Requirements

## 10.1. Design Principles

- Giữ nguyên nhận diện KCT Vault.
- Giữ nguyên phong cách Gallery giống ứng dụng Photos hiện đại.
- Ưu tiên ảnh và video.
- Không hiển thị thông số AI kỹ thuật trên trang chủ.
- Không làm rối thanh điều hướng.
- Không tạo quá nhiều tab chính.
- Hỗ trợ Light Mode và Dark Mode.
- Hỗ trợ Adaptive Layout.

## 10.2. Photos Home

Bổ sung khu vực Memories ở phía trên Gallery.

    Photos
    Search                       Profile

    Memories                  See All

    [Story 1] [Story 2] [Story 3]

    Today
    [Photo] [Photo] [Photo]

    Yesterday
    [Photo] [Photo] [Photo]

    Photos | Albums | Backup | Settings

### Memory Card

- Ảnh bìa.
- Tiêu đề.
- Khoảng thời gian.
- Số lượng ảnh.
- Trạng thái đã xem hoặc chưa xem.

Không để khu vực Memories chiếm quá nhiều diện tích Gallery.

Cho phép người dùng ẩn toàn bộ khu vực này.

## 10.3. Memories Home

Các khu vực:

- Featured Memories.
- On This Day.
- Recent Highlights.
- People.
- Trips.
- Then and Now.
- Monthly Recap.
- Yearly Recap.
- Saved Memories.

Chỉ hiển thị khu vực có dữ liệu thực tế.

## 10.4. Memory Story Viewer

- Fullscreen.
- Progress bar.
- Close.
- Play/Pause.
- Previous/Next.
- Mute.
- Favorite.
- Edit.
- Save.
- More Options.

## 10.5. Timeline Screen

- Timeline theo năm.
- Timeline theo tháng.
- Timeline theo sự kiện.
- Timeline theo người.
- Timeline theo địa điểm.
- Cuộn liên tục.
- Chọn mốc thời gian.
- Xem ảnh đại diện.
- Mở album hoặc sự kiện tương ứng.

## 10.6. Yearly Recap Screen

- Cover.
- Year Title.
- Photo Statistics.
- Monthly Highlights.
- People Highlights.
- Place Highlights.
- Event Highlights.
- Play Recap.
- Export Video.

## 10.7. Memory Editor

- Preview.
- Timeline.
- Add Photos.
- Remove Photos.
- Drag to Reorder.
- Change Title.
- Change Cover.
- Change Music.
- Change Template.
- Save.
- Export.

## 10.8. Memories Settings

- Enable Memories.
- Enable Notifications.
- Notification Frequency.
- Notification Time.
- Quiet Hours.
- Memory Types.
- Hide People.
- Hide Dates.
- Hide Locations.
- Hide Events.
- Music Preferences.
- AI Processing Preferences.
- Reset Personalization.
- Regenerate Memories.

## 10.9. Empty and Error States

Bắt buộc thiết kế:

- Chưa có ảnh.
- Chưa đủ ảnh tạo Memory.
- AI đang phân tích.
- AI bị tạm dừng.
- Memory đang được tạo.
- Memory không khả dụng.
- Ảnh cloud chưa tải.
- Vault đang khóa.
- Không có quyền thông báo.
- Video render thất bại.
- Không đủ dung lượng.

Không sử dụng ảnh demo thay thế dữ liệu thật trong production.

---

# 11. Platform Capability Matrix

| Chức năng | Android | iOS | Web | Desktop |
|---|---|---|---|---|
| Memory Generation | Có | Có | Có | Có |
| Event Clustering | Có | Có | Có | Có |
| Photo Ranking | Có | Có | Có | Có |
| Story Viewer | Có | Có | Có | Có |
| Timeline | Có | Có | Có | Có |
| Slideshow | Có | Có | Có | Có |
| Local Notification | Có | Có | Hạn chế | Adapter |
| Background Generation | Giới hạn | Giới hạn | Hạn chế | Khi app chạy |
| Video Export | Adapter | Adapter | Tùy browser | Adapter |
| Offline Memories | Có | Có | Tùy cache | Có |
| Encrypted Sync | Có | Có | Có | Có |

Phải triển khai Capability Detection.

Không hiển thị chức năng mà nền tảng không hỗ trợ.

Không giả lập thành công để vượt qua kiểm thử.

---

# 12. Yêu cầu phi chức năng

## 12.1. Hiệu năng

Các chỉ tiêu đề xuất:

| Chỉ tiêu | Mục tiêu |
|---|---|
| Cached Memories Home | Dưới 1 giây |
| Candidate Generation từ index 10.000 ảnh | Dưới 5 giây trên thiết bị tham chiếu |
| Memory Story Composition | Dưới 2 giây khi metadata sẵn sàng |
| Story Viewer | Không giật lag đáng kể |
| AI Processing | Không block UI |
| Full Library Scan | Có progress và resume |
| Cloud Download | Theo nhu cầu |
| Notification Deduplication | Không trùng |
| AI API Cost | 0 |
| External AI Upload | 0 |

Chỉ tiêu không bao gồm thời gian tải ảnh từ mạng hoặc inference toàn bộ thư viện lần đầu.

Phải benchmark trên thiết bị thực tế trước khi cam kết production.

## 12.2. Battery Optimization

- Chia nhỏ AI jobs.
- Giới hạn số tác vụ inference đồng thời.
- Tạm dừng khi thiết bị quá nóng.
- Tạm dừng khi pin yếu theo cấu hình.
- Ưu tiên xử lý khi đang sạc.
- Không phân tích lại ảnh không thay đổi.
- Không chạy vòng lặp nền liên tục.
- Không render video tự động khi chưa cần thiết.

## 12.3. Memory Optimization

- Không load toàn bộ ảnh vào RAM.
- Sử dụng ảnh thu nhỏ cho inference nếu phù hợp.
- Sử dụng batch processing.
- Sử dụng lazy loading.
- Sử dụng LRU Cache hiện tại.
- Giải phóng model không sử dụng khi cần.
- Giới hạn bộ nhớ video render.
- Hỗ trợ hủy tác vụ.

## 12.4. Security

- Client-side processing.
- Encrypted cloud metadata.
- Protected local metadata.
- Secure temporary files.
- No plaintext logging.
- No external AI upload.
- No tracking SDK mặc định.
- No hardcoded credentials.
- No sensitive notification preview mặc định.
- Không tự ý export ảnh ra thư mục công khai.

---

# 13. Acceptance Criteria

| ID | Scenario | Expected Result |
|---|---|---|
| AC-M01 | Có ảnh cùng ngày năm trước | Tạo On This Day Memory |
| AC-M02 | Không có ảnh phù hợp | Không tạo Memory giả |
| AC-M03 | Có nhiều ảnh cùng sự kiện | Phân nhóm thành Event |
| AC-M04 | Ảnh không có GPS | Vẫn phân nhóm nếu đủ tín hiệu |
| AC-M05 | Có nhiều ảnh gần trùng | Loại trùng trong Story |
| AC-M06 | Có ảnh yêu thích | Tăng mức ưu tiên |
| AC-M07 | Có ảnh mờ | Giảm điểm kỹ thuật |
| AC-M08 | Ảnh cũ có giá trị do người dùng chọn | Không loại bỏ tuyệt đối |
| AC-M09 | Tạo Memory | Có title và cover |
| AC-M10 | Không biết địa điểm | Không bịa tên địa điểm |
| AC-M11 | Có Person ID | Tạo People Memory phù hợp |
| AC-M12 | Person bị ẩn | Không xuất hiện trong Memory tự động |
| AC-M13 | Date Range bị ẩn | Không sử dụng ảnh trong khoảng đó |
| AC-M14 | Asset bị ẩn | Không hiển thị trong Story |
| AC-M15 | Event bị ẩn | Không tạo Event Memory |
| AC-M16 | Memory bị xóa | Không xóa ảnh gốc |
| AC-M17 | Người dùng đổi title | AI không ghi đè |
| AC-M18 | Người dùng đổi thứ tự | Giữ thứ tự đã chỉnh |
| AC-M19 | Chạy generation hai lần | Không tạo trùng Memory |
| AC-M20 | Mở Story | Phát đúng thứ tự |
| AC-M21 | Mất mạng | Xem được nội dung local |
| AC-M22 | Ảnh cloud chưa cache | Hiển thị trạng thái cần mạng |
| AC-M23 | Có quyền notification | Lập lịch đúng |
| AC-M24 | Không có quyền notification | Không gửi và không crash |
| AC-M25 | Đến Quiet Hours | Không gửi thông báo |
| AC-M26 | Notification đã gửi | Không gửi trùng |
| AC-M27 | Memory bị loại trừ sau khi lập lịch | Hủy notification |
| AC-M28 | Tap notification | Mở đúng Memory |
| AC-M29 | Vault đang khóa | Yêu cầu mở khóa |
| AC-M30 | Thay đổi timezone | Cập nhật lịch phù hợp |
| AC-M31 | Tạo Monthly Recap | Thống kê đúng dữ liệu |
| AC-M32 | Tạo Yearly Recap | Không tạo số liệu giả |
| AC-M33 | Export video | File video phát được |
| AC-M34 | Hủy render | Dừng và dọn file tạm |
| AC-M35 | Thiếu dung lượng | Thông báo và không mất dữ liệu |
| AC-M36 | Nền tảng không hỗ trợ render | Không giả lập export thành công |
| AC-M37 | Người dùng Like Memory | Cập nhật preference |
| AC-M38 | Reset personalization | Xóa trọng số đã học |
| AC-M39 | Sync Memory lên GitHub | Metadata được mã hóa |
| AC-M40 | Kiểm tra GitHub repository | Không có tên người plaintext |
| AC-M41 | Khôi phục trên thiết bị khác | Đọc được Saved Memories |
| AC-M42 | Hai thiết bị chỉnh sửa Memory | Không làm mất dữ liệu |
| AC-M43 | Update app | Database migration thành công |
| AC-M44 | AI model không khả dụng | Fallback hoặc báo lỗi rõ ràng |
| AC-M45 | Tắt toàn bộ Memories | Không tạo gợi nhắc mới |
| AC-M46 | App bị đóng giữa lúc xử lý | Có thể tiếp tục job |
| AC-M47 | Ảnh mới được thêm | Incremental indexing |
| AC-M48 | Memory đã lưu | Không tự hết hạn |
| AC-M49 | Kiểm tra network traffic | Không gửi ảnh đến AI bên ngoài |
| AC-M50 | Kiểm tra source code | Không sử dụng AI API trả phí |
| AC-M51 | Album bảo mật | Không xuất hiện mặc định |
| AC-M52 | Ngày 29/02 | Xử lý năm nhuận đúng |
| AC-M53 | Ảnh thiếu ngày chụp | Không tạo anniversary sai |
| AC-M54 | Xóa cache | Không xóa Memory đã lưu |
| AC-M55 | Model AI được cập nhật | Không mất chỉnh sửa thủ công |

---

# 14. Testing Strategy

## 14.1. Unit Tests

- Anniversary Engine.
- Date and Timezone Handling.
- Event Clustering.
- Photo Quality Scoring.
- Memory Ranking.
- Duplicate Detection.
- Privacy Filter.
- Title Generator.
- Story Composer.
- Notification Deduplication.
- Preference Learning.
- Recap Statistics.
- Memory ID Generation.

## 14.2. Integration Tests

- Local Photo AI Integration.
- Gallery Integration.
- Memory Database Migration.
- GitHub Encrypted Sync.
- Cross-device Restore.
- Local Notification.
- Deep Linking.
- Background Job Resume.
- Video Rendering.
- Offline Playback.

## 14.3. Security Tests

- Hidden Person Leakage.
- Hidden Asset Leakage.
- Locked Vault Access.
- Notification Privacy.
- Plaintext Metadata Inspection.
- Temporary File Inspection.
- Encrypted Sync Integrity.
- Invalid Memory Manifest.
- External Network Inspection.

## 14.4. Performance Dataset

| Dataset | Quy mô |
|---|---:|
| Small Library | 100 ảnh |
| Normal Library | 1.000 ảnh |
| Medium Library | 10.000 ảnh |
| Large Library | 50.000 ảnh |
| Video Dataset | 100 video |
| People Dataset | Nhiều nhóm khuôn mặt |
| Event Dataset | Nhiều sự kiện trùng thời gian |
| Missing Metadata Dataset | Ảnh thiếu EXIF/GPS |

Dataset kiểm thử phải có quyền sử dụng phù hợp.

Không sử dụng ảnh cá nhân của người dùng để đưa vào repository source code hoặc CI logs.

---

# 15. Development Roadmap

## Phase 1 – Memories Core

Priority: P0

- Photo Intelligence Index.
- On This Day.
- Event Detection.
- Quality Ranking.
- Duplicate Filtering.
- Memory Ranking.
- Title Generator.
- Privacy Filter.
- Memory Database.
- Memories Home.
- Story Viewer.

## Phase 2 – Proactive Memories

Priority: P0

- Memory Scheduler.
- Local Notifications.
- Quiet Hours.
- Deep Links.
- Background Adapter.
- Offline Support.
- Incremental Generation.
- Crash Recovery.

## Phase 3 – Intelligent Stories

Priority: P1

- People Memories.
- Trip Memories.
- Growth Timeline.
- Forgotten Moments.
- Monthly Recap.
- Yearly Recap.
- Memory Editor.
- Saved Memories.

## Phase 4 – Creative Engine

Priority: P1

- Automatic Slideshow.
- Video Timeline.
- Transition Engine.
- Music Selection.
- Highlight Video.
- Export Video.
- Render Queue.

## Phase 5 – Personalization and Sync

Priority: P1

- Local Learning.
- Preference Ranking.
- Encrypted Memories Sync.
- Cross-device Restore.
- Conflict Resolution.
- Privacy Synchronization.

## Phase 6 – Optimization

- Large Library Benchmark.
- Battery Optimization.
- Memory Optimization.
- Platform Capability Review.
- Accessibility.
- UI Polish.
- Security Review.
- Production Readiness.

---

# 16. Definition of Done

Module AI Memories chỉ được xem là hoàn thành khi:

1. Sử dụng ảnh và video thật.
2. Tích hợp Local Photo AI Engine hiện tại.
3. Tự tạo Memories từ metadata và AI index.
4. Tự phân nhóm sự kiện.
5. Tự lựa chọn ảnh.
6. Tự loại ảnh gần trùng.
7. Tự tạo tiêu đề.
8. Có Story Viewer hoạt động.
9. Có Timeline hoạt động.
10. Có On This Day.
11. Có People Memories.
12. Có Monthly Recap.
13. Có Yearly Recap.
14. Có Local Notifications.
15. Có Memory Scheduler.
16. Có Privacy Exclusion.
17. Có Memory Editor.
18. Có Local Personalization.
19. Có Slideshow.
20. Có Video Export trên nền tảng hỗ trợ.
21. Có Encrypted Memories Sync.
22. Hoạt động offline với dữ liệu sẵn có.
23. Không sử dụng backend riêng.
24. Không sử dụng AI API trả phí.
25. Không upload ảnh đến AI bên ngoài.
26. Không làm mất ảnh gốc.
27. Không làm hỏng Backup và Restore hiện tại.
28. Không ghi đè chỉnh sửa người dùng.
29. Không tạo dữ liệu hoặc tiến độ giả.
30. Hoàn thành các acceptance criteria áp dụng.
31. Build thành công các nền tảng được hỗ trợ.
32. Có tài liệu hướng dẫn và báo cáo benchmark.

---

# 17. Chỉ thị bắt buộc cho AI Coding Agent

Bạn là Senior Flutter Architect, AI Engineer, Mobile Engineer, Security Engineer và QA Engineer chịu trách nhiệm triển khai module KCV AI Memories Engine.

Hãy thực hiện theo thứ tự:

1. Kiểm tra toàn bộ source code hiện tại.
2. Xác định các module Local Photo AI đã tồn tại.
3. Kiểm tra database schema.
4. Kiểm tra Gallery, Backup, Restore và GitHub Sync.
5. Tạo nhánh phát triển riêng.
6. Lập danh sách chức năng đã có và chưa có.
7. Xây dựng implementation plan theo dependency.
8. Tái sử dụng các service hiện tại.
9. Thực hiện database migration an toàn.
10. Triển khai Memories Core.
11. Triển khai UI/UX đồng nhất.
12. Triển khai Notification và Scheduler.
13. Triển khai các loại Memory nâng cao.
14. Triển khai Slideshow và Video Export.
15. Triển khai Personalization.
16. Triển khai Encrypted Sync.
17. Viết unit test.
18. Viết integration test.
19. Kiểm tra bảo mật.
20. Benchmark trên dữ liệu thực tế.
21. Build các nền tảng.
22. Sửa lỗi phát hiện được.
23. Cập nhật tài liệu.
24. Commit theo từng nhóm chức năng hoàn chỉnh.

## Quy định triển khai

- Không chỉ tạo UI mockup.
- Không tạo button không có chức năng.
- Không sử dụng fake AI result.
- Không sử dụng hardcoded Memory.
- Không tạo ảnh mẫu thay cho ảnh thật.
- Không báo hoàn thành khi chỉ build giao diện.
- Không thay thế Flutter bằng framework khác.
- Không thêm backend.
- Không gọi OpenAI, Gemini hoặc API AI cloud.
- Không phá vỡ kiến trúc mã hóa hiện tại.
- Không tự ý xóa ảnh người dùng.
- Không force push.
- Không bỏ qua test lỗi.
- Không làm mất database cũ.
- Không tự ý thay đổi nhận diện ứng dụng.

Nếu một chức năng không khả thi trên một nền tảng, phải:

1. Ghi rõ nguyên nhân.
2. Cung cấp phương án thay thế nếu có.
3. Cập nhật Platform Capability Matrix.
4. Không báo trạng thái thành công giả.

## Deliverables

- Source code Flutter hoàn chỉnh.
- Database migrations.
- Local Memories Engine.
- Story Viewer.
- Memory Timeline.
- Memory Scheduler.
- Notification Adapter.
- Video Render Adapter.
- Encrypted Sync Integration.
- Unit Tests.
- Integration Tests.
- Benchmark Report.
- Security Report.
- Platform Capability Matrix.
- Build Artifacts.
- Updated README.
- Updated BRD.
- Updated CHANGELOG.

Mục tiêu cuối cùng:

Biến KCT Vault từ ứng dụng sao lưu ảnh mã hóa thành một Private Intelligent Photo Cloud có khả năng tự động hiểu, tổ chức, kể lại và gợi nhắc những kỷ niệm cá nhân bằng AI local, không cần backend và không phát sinh chi phí token AI.

## Phụ lục triển khai 0.8.0

[Đối chiếu phạm vi, kiểm thử và giới hạn nền tảng](MEMORIES.md). Các yêu cầu chưa đạt vẫn nằm trong phạm vi BRD.
