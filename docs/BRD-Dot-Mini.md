# **BRD KCT Dot Mini – Local AI Agent v1.0**

*Điều chỉnh theo source code thực tế của KCT Vault 0.7.0+12.*

Tôi đã kết nối plugin GitHub và đọc trực tiếp nhánh [feature/local-photo-ai](https://github.com/aiautotool/gitphoto/tree/feature/local-photo-ai?utm_source=chatgpt.com) của repository `aiautotool/gitphoto`.

Có một điểm rất thuận lợi: **KCT Vault đã có AI phân loại ảnh chạy local bằng Apple Vision, bộ nhớ metadata mã hóa, cơ chế học từ nhãn người dùng, tìm kiếm và album thông minh.**

Vì vậy, không cần xây dựng thêm một hệ thống AI độc lập nặng hàng trăm MB. KCT Dot nên trở thành lớp điều phối thông minh sử dụng những năng lực sẵn có của ứng dụng.

# **Phần I. Phân tích AI hiện tại**

## **1. Công nghệ đang sử dụng**

| Thành phần        | Source hiện tại            |
| ----------------- | -------------------------- |
| Framework         | Flutter / Dart             |
| Phiên bản         | 0.7.0+12                   |
| AI hình ảnh       | Apple Vision               |
| Kết nối native AI | MethodChannel `kcv/vision` |
| Bộ nhớ AI         | SmartStore                 |
| Mã hóa            | KCV                        |
| Tìm kiếm          | Keyword, taxonomy, alias   |
| Background Worker | WorkManager                |
| Đồng bộ           | GitHub Private Repository  |
| LLM               | Chưa tích hợp              |
| Vector Database   | Chưa tích hợp              |

Nguồn: [pubspec.yaml](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/pubspec.yaml?utm_source=chatgpt.com) · [smart_store.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/smart_store.dart?utm_source=chatgpt.com)

## **2. Đánh giá các năng lực hiện có**

| Năng lực                       | Trạng thái trong source |
| ------------------------------ | ----------------------- |
| Phân loại ảnh offline trên iOS | Đã có                   |
| Tự động gán hashtag            | Đã có                   |
| Phân loại trước khi upload     | Đã có                   |
| Bộ nhớ kết quả AI mã hóa       | Đã có                   |
| Ghi nhận chỉnh sửa nhãn        | Đã có                   |
| Tìm kiếm không dấu             | Đã có                   |
| Tìm kiếm AND / OR / NOT        | Đã có                   |
| Album theo quy tắc             | Đã có                   |
| Đồng bộ nhãn mã hóa            | Đã có                   |
| Nhận diện danh tính khuôn mặt  | Chưa có                 |
| Semantic Search bằng vector    | Chưa có                 |
| Chatbot                        | Chưa có                 |
| Trí nhớ hội thoại              | Chưa có                 |
| Học sở thích tổng quát         | Chưa có                 |
| Agent chủ động đề xuất         | Chưa có                 |
| AI phân loại ảnh Android       | Chưa có                 |

Trạng thái trên phản ánh code và tài liệu đã đọc, không đồng nghĩa với việc tất cả chức năng đã được nghiệm thu trên thiết bị thật.

## **3. Phân tích thuật toán AI hiện tại**

**Ảnh từ thiết bị**

**Thumbnail 320 × 320**

Không cần phân tích toàn bộ ảnh gốc

**Apple Vision AI**

Phân loại trực tiếp trên iPhone

**Taxonomy Engine**

23 nhóm chủ đề và từ đồng nghĩa

## **≥ 75%**

Tự gán nhãn

## **45–75%**

Gợi ý nhãn

## **Dưới 45%**

Bỏ qua

**SmartStore**

Lưu kết quả AI bằng KCV mã hóa

**Search / Smart Album / GitHub Sync**

Các ngưỡng trên là điểm confidence của model, chưa phải xác suất chính xác đã được hiệu chuẩn.

Source: [tags.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/tags.dart?utm_source=chatgpt.com) · [smart_jobs.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/smart_jobs.dart?utm_source=chatgpt.com)

## **4. Những ưu điểm nên giữ nguyên**

- Không phải tải thêm model AI trên iPhone.
- Không phát sinh chi phí token.
- Cache kết quả AI theo SHA-256 của thumbnail và phiên bản model.
- Giới hạn chờ phân tích trước upload là 3 giây; nếu chưa xong có thể lưu trạng thái `AI_PENDING`.
- Nhãn do người dùng sửa được ưu tiên hơn nhãn AI.
- Metadata AI được mã hóa trước khi đồng bộ.
- Tìm kiếm cục bộ không cần gửi câu truy vấn lên máy chủ.

## **5. Những hạn chế cần nâng cấp**

AI hiện tại chủ yếu là **Photo Classification Engine**, chưa phải AI Agent.

Nó có khả năng nhìn ảnh và gán nhãn, nhưng chưa có lớp hiểu câu nói, lập kế hoạch, ghi nhớ hội thoại hoặc chủ động tương tác với người dùng.

Bộ nhớ SmartStore hiện lưu ba loại sự kiện:

```
edit  → Thay đổi nhãn
ai    → Kết quả phân loại
rule  → Quy tắc album
```

Đây là nền tảng rất phù hợp để xây dựng Dot Mini. Tuy nhiên, việc người dùng sửa nhãn hiện chỉ tạo quy tắc ghi đè cho ảnh tương ứng, chưa phải cơ chế huấn luyện lại AI hoặc học tổng quát sang những ảnh khác.

**Kết luận: Không thay thế AI hiện tại. Chỉ bổ sung Agent Engine ở phía trên.**

# **Phần II. BRD nâng cấp KCT Dot Mini**

## **6. Mục tiêu sản phẩm**

| Thuộc tính               | Yêu cầu                           |
| ------------------------ | --------------------------------- |
| Tên tính năng            | KCT Dot Mini                      |
| Ứng dụng                 | KCT Vault                         |
| Baseline                 | `feature/local-photo-ai`          |
| Nhánh phát triển đề xuất | `feature/dot-mini`                |
| Ngôn ngữ                 | Dart + native platform bridge     |
| AI API bên ngoài         | Không sử dụng                     |
| AI Server                | Không sử dụng                     |
| LLM                      | Không bắt buộc, không tích hợp V1 |
| AI xử lý hình ảnh        | Tái sử dụng Apple Vision          |
| Bộ nhớ                   | Mở rộng từ SmartStore             |
| Chi phí token            | 0 đồng                            |
| Nền tảng ưu tiên         | iOS, sau đó Android               |

Dot Mini phải tạo cảm giác là một trợ lý cá nhân có trí nhớ, có khả năng chủ động, thay vì chỉ là một ô tìm kiếm ảnh được đổi tên thành chatbot.

## **7. Thiết kế giao diện**

Giao diện nên đơn giản, không làm thay đổi cấu trúc thư viện hiện tại của KCT Vault.

## **KCT Vault**

Private

# **Chào bạn, tôi là Dot.**

Local AI · Không sử dụng cloud AI

**Hôm nay trong Vault**

Tôi đã kiểm tra thư viện và tìm thấy một số điều thú vị dành cho bạn.

24 ảnh mới được phân loại

12 mục đang chờ sao lưu

1 kỷ niệm đáng xem lại

Tìm ảnh đi biểnKỷ niệm hôm nayKiểm tra sao lưu

DotHoạt độngTrí nhớCài đặt

Demo tương tác giao diện · Dữ liệu giả lập

## **8. Kiến trúc mới dựa trên source hiện tại**

# **KCT Dot Mini**

Conversational UI

**Dot Engine – Mới**

Intent · Context · Planning · Response

**Memory Engine**

Trí nhớ người dùng · Mới

**Learning Engine**

Học từ phản hồi · Mới

**Skill Registry**

Điều phối chức năng · Mới

**Proactive Engine**

Chủ động đề xuất · Mới

**KCT Vault Core – Tái sử dụng**

smart_store.dart

Bộ nhớ mã hóa

tags.dart

Taxonomy và tìm kiếm

smart_jobs.dart

AI Job

catalog.dart

Danh mục ảnh

sync.dart

Đồng bộ

kcv.dart

Mã hóa

**Apple Vision + Local Storage**

Không cần thêm LLM Runtime

## **9. Danh sách yêu cầu nghiệp vụ**

| ID      | Chức năng                        | Ưu tiên |
| ------- | -------------------------------- | ------- |
| DOT-001 | Giao diện trò chuyện             | P0      |
| DOT-002 | Nhận diện ý định tiếng Việt, Anh | P0      |
| DOT-003 | Tìm kiếm ảnh bằng câu tự nhiên   | P0      |
| DOT-004 | Ghi nhớ ngữ cảnh hội thoại       | P0      |
| DOT-005 | Kiểm tra trạng thái sao lưu      | P0      |
| DOT-006 | Tạo album theo yêu cầu           | P0      |
| DOT-007 | Trí nhớ dài hạn mã hóa           | P0      |
| DOT-008 | Tự tổng hợp hoạt động trong ngày | P1      |
| DOT-009 | Chủ động gợi nhắc kỷ niệm        | P1      |
| DOT-010 | Học sở thích từ phản hồi         | P1      |
| DOT-011 | Tạo nhiệm vụ định kỳ             | P1      |
| DOT-012 | Gợi ý nhãn và album              | P1      |
| DOT-013 | Nhật ký hoạt động của AI         | P1      |
| DOT-014 | Quản lý và xóa trí nhớ           | P0      |
| DOT-015 | Tạm dừng toàn bộ Dot             | P0      |
| DOT-016 | Phân tích ảnh local Android      | P2      |
| DOT-017 | Nhóm khuôn mặt local             | P2      |
| DOT-018 | Tìm ảnh gần giống nhau           | P2      |

# **Phần III. Thuật toán AI Mini**

## **10. Intent Engine – Hiểu ngôn ngữ không cần LLM**

Tận dụng hàm `fold()`, `canonical()` và taxonomy trong `tags.dart` để xây dựng bộ phân tích câu lệnh.

Ví dụ:

| Người dùng nói                | Intent                |
| ----------------------------- | --------------------- |
| Tìm ảnh đi biển năm ngoái     | `search_media`        |
| Có bao nhiêu ảnh mèo?         | `count_media`         |
| Tạo album ảnh cà phê          | `create_album`        |
| Hôm nay có gì mới?            | `daily_digest`        |
| Ảnh đã sao lưu hết chưa?      | `backup_status`       |
| Phân tích lại ảnh này         | `reanalyze_media`     |
| Nhớ rằng tôi thích ảnh biển   | `remember_preference` |
| Nhắc tôi xem ảnh mỗi chủ nhật | `create_schedule`     |
| Ngày này năm ngoái            | `recall_memory`       |
| Bạn nhớ gì về tôi?            | `list_memory`         |

Pipeline xử lý:

```
User Input
    ↓
Unicode Normalization
    ↓
Intent Classification
    ↓
Entity Extraction
    ↓
Temporal Resolution
    ↓
Context Resolution
    ↓
Skill Execution
    ↓
Response Generation
```

Ví dụ câu lệnh:

"Tìm ảnh đi biển năm ngoái, không lấy video."

```
{
  "intent": "search_media",
  "entities": {
    "tags": ["biển"],
    "mediaType": "image",
    "dateRange": {
      "type": "last_year"
    }
  },
  "confidence": 0.94,
  "requiresConfirmation": false
}
```

Sau khi xác định năm cụ thể theo thời gian thiết bị, Dot gọi bộ tìm kiếm hiện tại hoặc adapter bổ sung bộ lọc ngày.

Không cần model sinh văn bản.

### **Thuật toán chấm điểm intent**

\\[ S=0.45K+0.25P+0.20E+0.10C \\]

| Biến | Ý nghĩa                |
| ---- | ---------------------- |
| K    | Độ khớp từ khóa        |
| P    | Độ khớp mẫu câu        |
| E    | Độ đầy đủ của thực thể |
| C    | Ngữ cảnh hội thoại     |

Ngưỡng đề xuất ban đầu:

- Từ 0,8: thực hiện truy vấn đọc dữ liệu.
- Từ 0,5 đến dưới 0,8: hỏi xác nhận ý định.
- Dưới 0,5: hỏi lại hoặc hiển thị chức năng được hỗ trợ.

Đây là điểm heuristic, cần hiệu chỉnh bằng bộ testcase tiếng Việt thực tế.

## **11. Context Engine – Hội thoại nhiều lượt**

Dot cần hiểu câu nói tiếp theo mà không bắt người dùng nhắc lại toàn bộ yêu cầu.

Tìm ảnh đi biển.

Tôi tìm thấy 126 ảnh.

Chỉ lấy năm ngoái.

Còn 38 ảnh trong năm ngoái.

Bỏ video ra.

Còn 32 ảnh.

Tạo album cho tôi.

Bạn muốn lưu album 32 ảnh này với tên Biển năm ngoái?

Ví dụ hội thoại với dữ liệu giả lập

Context được lưu dưới dạng JSON thay vì phải đưa toàn bộ lịch sử vào prompt LLM.

```
{
  "activeIntent": "search_media",
  "activeFilters": {
    "tags": ["biển"],
    "year": 2025,
    "type": "image"
  },
  "lastResultCount": 32,
  "pendingAction": "create_album"
}
```

## **12. Memory Engine – Bộ nhớ dài hạn**

Không cần đưa SQLite, SQLCipher hoặc Vector Database vào ngay. Source hiện tại đã có cơ chế lưu và đọc memo mã hóa thông qua SmartStore.

Đề xuất tạo một lớp `DotMemoryStore` sử dụng cùng cơ chế KCV, nhưng có namespace và schema riêng.

| Memory      | Nội dung                             |
| ----------- | ------------------------------------ |
| Profile     | Tên gọi người dùng                   |
| Preferences | Chủ đề ảnh yêu thích                 |
| Facts       | Thông tin người dùng yêu cầu ghi nhớ |
| Context     | Ngữ cảnh cuộc hội thoại              |
| Feedback    | Phản hồi đúng/sai                    |
| Tasks       | Nhiệm vụ và lịch thực hiện           |
| Activity    | Nhật ký hành động                    |
| Suggestions | Gợi ý đã gửi và phản hồi             |

Ví dụ:

```
{
  "schemaVersion": 1,
  "id": "memory_001",
  "type": "preference",
  "key": "favorite_photo_topic",
  "value": "biển",
  "source": "user_confirmed",
  "weight": 0.85,
  "scope": "current_vault",
  "enabled": true
}
```

Yêu cầu quan trọng: không ghi trực tiếp loại sự kiện mới vào `.kcv/records/` hiện tại, vì `SmartStore.read()` và `flush()` đang kiểm tra whitelist các loại record. Dot Memory V1 nên lưu riêng trên thiết bị, được mã hóa và có chức năng xuất/nhập riêng nếu cần.

## **13. Learning Engine – Học mà không huấn luyện model**

Dot cần học từ hành động thực tế của người dùng.

| Hành động                     | AI học được              |
| ----------------------------- | ------------------------ |
| Xác nhận hashtag              | Tăng độ ưu tiên của nhãn |
| Từ chối hashtag               | Giảm độ ưu tiên          |
| Tìm ảnh cùng chủ đề nhiều lần | Tăng trọng số sở thích   |
| Lưu album                     | Ghi nhớ tổ hợp bộ lọc    |
| Bỏ qua thông báo              | Giảm tần suất đề xuất    |
| Yêu cầu ghi nhớ               | Tạo bộ nhớ xác nhận      |
| Sửa thông tin đã nhớ          | Cập nhật bộ nhớ          |

Thuật toán cập nhật:

\\[ W\_{new}=0.9W\_{old}+0.1R \\]

Trong đó R là phản hồi từ 0 đến 1.

Trọng số này dùng để xếp hạng gợi ý và kết quả tìm kiếm, không tự động thay đổi kết quả phân loại Apple Vision hay danh tính người trong ảnh.

## **14. Skill Engine – Biến chức năng app thành năng lực AI**

Thay vì xây dựng nhiều AI Agent riêng, chỉ cần một Dot Engine với các Skill có đầu vào và đầu ra rõ ràng.

| Skill         | Tái sử dụng                |
| ------------- | -------------------------- |
| SearchSkill   | `tags.dart`                |
| CountSkill    | `catalog.dart`             |
| AlbumSkill    | SmartStore rule            |
| TagSkill      | SmartStore edit            |
| VisionSkill   | `smart_jobs.dart`          |
| BackupSkill   | `backup.dart`, `sync.dart` |
| StorageSkill  | `free_space.dart`          |
| MemorySkill   | Module mới                 |
| TimelineSkill | Metadata ngày chụp         |
| ReminderSkill | Scheduler mới              |
| DigestSkill   | Tổng hợp dữ liệu hiện có   |

Ví dụ interface:

```
abstract class DotSkill {
  String get name;

  Future<DotResult> execute(
    DotContext context,
    Map<String, dynamic> arguments,
  );
}
```

Dot chỉ được thực thi những Skill đã đăng ký. Không có quyền tự sinh và chạy mã Dart, shell hoặc truy cập file tùy ý.

# **Phần IV. Khả năng chủ động tương tự DOT**

## **15. Proactive Engine**

Đây là chức năng quan trọng nhất để phân biệt Dot Mini với chatbot thông thường.

Source hiện tại đã có lịch quét ảnh khi mở app, quay lại app, mỗi hai phút khi đang mở và khi hệ điều hành cấp thời gian chạy nền. Dot nên tận dụng vòng đời này thay vì tạo một background service chạy liên tục.

| Trigger                 | Hành động của Dot                 |
| ----------------------- | --------------------------------- |
| Có ảnh mới              | Tổng hợp kết quả phân loại        |
| Mở ứng dụng             | Kiểm tra công việc còn tồn đọng   |
| Đến ngày kỷ niệm        | Gợi ý xem lại ảnh                 |
| Nhiều ảnh cùng chủ đề   | Đề xuất tạo album                 |
| Có ảnh chưa phân loại   | Đề xuất phân tích bổ sung         |
| Sao lưu thất bại        | Thông báo nguyên nhân đã ghi nhận |
| Kho gần đầy             | Cảnh báo dung lượng               |
| Đến lịch người dùng đặt | Thực hiện nhiệm vụ được cấp quyền |
| Người dùng sửa nhãn     | Cập nhật trọng số sở thích        |

### **Thuật toán ưu tiên công việc**

\\[ Priority=0.4U+0.3V+0.2P+0.1T \\]

Trong đó U là mức độ khẩn cấp, V là giá trị mang lại, P là mức độ phù hợp sở thích, T là yếu tố thời gian.

Dot cần giới hạn số lượng thông báo, tránh liên tục làm phiền người dùng.

## **16. Memory Timeline – Kỷ niệm tự động**

Không cần model AI mới để xây dựng chức năng này.

Tận dụng metadata ngày chụp, hashtag và danh mục ảnh đã có để tạo các nhóm ký ức.

| Loại ký ức                     | Thuật toán                  |
| ------------------------------ | --------------------------- |
| Ngày này năm xưa               | So khớp ngày và tháng       |
| Một tuần của bạn               | Nhóm ảnh theo tuần          |
| Tháng này năm ngoái            | So khớp tháng               |
| Chủ đề yêu thích               | Xếp hạng hashtag            |
| Một ngày đáng nhớ              | Nhóm ngày có nhiều ảnh      |
| Những khoảnh khắc bị lãng quên | Ảnh cũ ít được xem          |
| Câu chuyện theo chủ đề         | Nhóm ảnh có nhãn tương đồng |

Điểm xếp hạng ký ức đề xuất:

\\[ M=0.30A+0.25P+0.20D+0.15N+0.10F \\]

Trong đó A là mức độ phù hợp ngày kỷ niệm, P là sở thích, D là độ đa dạng, N là độ mới của gợi ý, F là phản hồi trước đây.

## **17. Personality Engine – Tính cách của Dot**

Không nhất thiết phải sử dụng LLM để tạo cảm giác trò chuyện tự nhiên. Có thể xây dựng database mẫu câu kết hợp với dữ liệu thực tế và trạng thái hội thoại.

```
{
  "intent": "daily_digest",
  "templates": [
    "Hôm nay Vault có {count} ảnh mới.",
    "Tôi vừa sắp xếp thêm {count} bức ảnh cho bạn.",
    "Có {count} khoảnh khắc mới trong thư viện.",
    "Thư viện của bạn vừa có thêm {count} ảnh."
  ]
}
```

Mỗi intent nên có nhiều biến thể câu trả lời, tránh lặp lại liên tục. Hỗ trợ giọng điệu thân thiện, chuyên nghiệp hoặc ngắn gọn.

Dot không được thông báo đã hoàn thành công việc nếu Skill chưa trả về kết quả thành công.

# **Phần V. Thiết kế source code**

## **18. Cấu trúc thư mục nâng cấp**

Giữ nguyên các file hiện tại, bổ sung module `dot/` theo cấu trúc Flutter đang sử dụng.

```
lib/
├── smart_store.dart          [Existing]
├── smart_jobs.dart           [Existing]
├── smart_screen.dart         [Existing]
├── tags.dart                 [Existing]
├── catalog.dart              [Existing]
├── sync.dart                 [Existing]
├── backup.dart               [Existing]
├── kcv.dart                  [Existing]
│
└── dot/
    ├── dot_engine.dart
    ├── dot_models.dart
    ├── dot_controller.dart
    │
    ├── intelligence/
    │   ├── intent_engine.dart
    │   ├── entity_extractor.dart
    │   ├── temporal_parser.dart
    │   ├── context_engine.dart
    │   ├── response_engine.dart
    │   └── personality_engine.dart
    │
    ├── memory/
    │   ├── dot_memory_store.dart
    │   ├── preference_engine.dart
    │   └── feedback_engine.dart
    │
    ├── skills/
    │   ├── skill_registry.dart
    │   ├── search_skill.dart
    │   ├── album_skill.dart
    │   ├── tag_skill.dart
    │   ├── vision_skill.dart
    │   ├── backup_skill.dart
    │   └── memory_skill.dart
    │
    ├── proactive/
    │   ├── event_engine.dart
    │   ├── task_scheduler.dart
    │   ├── suggestion_engine.dart
    │   ├── timeline_engine.dart
    │   └── daily_digest.dart
    │
    ├── data/
    │   ├── intents_vi.json
    │   ├── intents_en.json
    │   ├── entities.json
    │   ├── responses_vi.json
    │   └── responses_en.json
    │
    └── ui/
        ├── dot_screen.dart
        ├── dot_orb.dart
        ├── dot_activity.dart
        ├── dot_memory.dart
        └── dot_settings.dart
```

## **19. Database kiến thức mở rộng**

Dot Mini nên sử dụng database JSON có thể cập nhật theo phiên bản app, giúp tăng khả năng hiểu ngôn ngữ mà không cần tải model mới.

| Dataset                  | Mục tiêu V1 |
| ------------------------ | ----------- |
| Intent                   | 30          |
| Mẫu câu nhận diện        | 1.500       |
| Biến thể câu trả lời     | 500         |
| Từ đồng nghĩa            | 1.000       |
| Mẫu hội thoại nhiều lượt | 200         |
| Quy tắc suy luận         | 100         |
| Kịch bản chủ động        | 50          |
| Testcase AI              | 500         |

Các con số này là mục tiêu xây dựng dataset, không phải dữ liệu đã có trong repository.

Cho phép mở rộng kiến thức bằng JSON, nhưng cần kiểm tra schema và không cho dataset tự đăng ký hành động có quyền cao.

## **20. Tối ưu hiệu năng**

So với phương án sử dụng Mini LLM trước đó, phương án mới nhẹ hơn đáng kể.

### **So sánh dung lượng AI bổ sung**

Ước tính thiết kế, chưa benchmark

Dot Mini – Dart + JSON

**≤ 5 MB**

Dot + Mini LLM 0.6B Q4

**\~450 MB**

Dot + LLM 1.7B Q4

**\~1.100 MB**

Dot + LLM 4B Q4

**\~2.500 MB**

| Chỉ tiêu                                | Mục tiêu nghiệm thu            |
| --------------------------------------- | ------------------------------ |
| Dung lượng module Dot bổ sung           | ≤ 5 MB                         |
| RAM bổ sung khi xử lý intent            | ≤ 30 MB                        |
| Phân tích intent                        | ≤ 100 ms                       |
| Phản hồi không cần truy vấn ảnh         | ≤ 300 ms                       |
| Tìm kiếm 10.000 metadata đã lập chỉ mục | ≤ 500 ms                       |
| Độ chính xác intent trên tập test       | ≥ 90%                          |
| Chi phí API AI                          | 0 đồng                         |
| Số model LLM bổ sung                    | 0                              |
| Hoạt động offline                       | Có, với dữ liệu đã có trên máy |

Không tính RAM và dung lượng của Apple Vision, Flutter runtime, ảnh, cache hoặc các thành phần hiện hữu vào ngân sách bổ sung của Dot.

# **Phần VI. Bảo mật và kiểm thử**

## **21. Ma trận quyền hạn**

| Hành động                    | Tự thực hiện           | Xác nhận                   |
| ---------------------------- | ---------------------- | -------------------------- |
| Tìm kiếm ảnh                 | Có                     | Không                      |
| Đếm ảnh                      | Có                     | Không                      |
| Tổng hợp trạng thái          | Có                     | Không                      |
| Gợi ý kỷ niệm                | Có                     | Không                      |
| Phân tích ảnh                | Khi đã bật AI          | Không                      |
| Tạo album                    | Theo quyền đã cấp      | Có mặc định                |
| Sửa nhãn                     | Không mặc định         | Có                         |
| Sao lưu                      | Theo cấu hình hiện tại | Theo chính sách Vault      |
| Xóa ảnh                      | Không                  | Qua luồng xác minh hiện có |
| Thay đổi khóa mã hóa         | Không                  | Qua luồng bảo mật hiện có  |
| Gửi dữ liệu cho AI bên ngoài | Không                  | Không hỗ trợ               |

Dot không được phép bỏ qua quy trình xác minh bản sao hiện có trong KCT Vault để giải phóng dung lượng.

## **22. Acceptance Criteria**

| ID | Mô tả cách làm                    | Mong muốn                             | Yes/No |
| -- | --------------------------------- | ------------------------------------- | ------ |
| 1  | Bật chế độ máy bay, hỏi Dot       | Phản hồi bằng dữ liệu local           |        |
| 2  | Tìm ảnh biển năm ngoái            | Lọc đúng nhãn và năm                  |        |
| 3  | Nói tiếp "bỏ video"               | Giữ bộ lọc trước đó                   |        |
| 4  | Yêu cầu tạo album                 | Hiện xác nhận và lưu rule đúng        |        |
| 5  | Yêu cầu ghi nhớ sở thích          | Lưu bộ nhớ mã hóa                     |        |
| 6  | Đóng và mở lại app                | Khôi phục trí nhớ đã lưu              |        |
| 7  | Từ chối gợi ý                     | Cập nhật trọng số phù hợp             |        |
| 8  | Chuyển sang Vault khác            | Không rò rỉ trí nhớ giữa các kho      |        |
| 9  | Yêu cầu xóa ảnh                   | Không tự động xóa                     |        |
| 10 | AI Vision không khả dụng          | Dot vẫn hỗ trợ tìm kiếm metadata      |        |
| 11 | Có ảnh AI_PENDING                 | Không báo đã phân loại thành công     |        |
| 12 | Thiết bị nóng hoặc pin yếu        | Hoãn tác vụ phân tích ảnh             |        |
| 13 | Tắt Dot                           | Ngừng gợi ý và nhiệm vụ riêng của Dot |        |
| 14 | Xóa trí nhớ Dot                   | Không ảnh hưởng dữ liệu ảnh và nhãn   |        |
| 15 | Kiểm tra lưu lượng mạng           | Không có request tới dịch vụ AI       |        |
| 16 | Nâng cấp từ 0.7.0                 | Không mất ảnh, nhãn, album, khóa      |        |
| 17 | Hệ điều hành ngắt background task | Có thể tiếp tục, không tạo việc trùng |        |
| 18 | Nhập câu lệnh không hỗ trợ        | Không tự bịa dữ liệu hoặc hành động   |        |

# **Phần VII. Roadmap triển khai**

V0.8.0

**Dot Foundation**

Giao diện Dot, Intent Engine, Context Engine, Search Skill, Backup Skill.

V0.8.1

**Dot Memory**

Trí nhớ mã hóa, sở thích, quản lý hội thoại, học từ phản hồi.

V0.8.2

**Dot Proactive**

Event Engine, Daily Digest, Timeline, gợi ý kỷ niệm.

V0.8.3

**Dot Automation**

Lịch nhiệm vụ, Skill Registry, quản lý quyền và nhật ký.

V0.8.4

**Dot Intelligence**

Mở rộng dataset, cải thiện suy luận, hội thoại nhiều lượt.

V0.9.0

**Dot Production**

Benchmark, kiểm thử bảo mật, tối ưu pin, hoàn thiện trải nghiệm.

## **23. Những yêu cầu bắt buộc dành cho AI Developer**

# MASTER PROMPT — KCT Dot Mini

Phát triển KCT Dot Mini trực tiếp trên source Flutter hiện tại của KCT Vault.

Repository: [https://github.com/aiautotool/gitphoto](https://github.com/aiautotool/gitphoto)

Baseline: feature/local-photo-ai

Tạo nhánh mới: feature/dot-mini

## Nguyên tắc kiến trúc

1. Không viết lại ứng dụng.
2. Không sử dụng OpenAI API, Gemini API, Groq API hoặc dịch vụ AI bên ngoài.
3. Không tích hợp LLM trong phiên bản đầu tiên.
4. Không yêu cầu server AI riêng.
5. Ưu tiên Dart thuần, JSON Dataset, Intent Recognition, Rule Engine và Context Engine.
6. Tái sử dụng Apple Vision thông qua MethodChannel kcv/vision.
7. Tái sử dụng smart_store.dart, smart_jobs.dart, tags.dart, catalog.dart, backup.dart, sync.dart và kcv.dart.
8. Không thay đổi định dạng KCV hiện tại nếu không có kế hoạch migration tương thích.
9. Tách Dot Memory khỏi các record edit, ai, rule hiện có.
10. Không làm hỏng chức năng sao lưu, khôi phục, mã hóa và tìm kiếm.

## Chức năng cần phát triển

- Dot UI với quả cầu AI và trạng thái hoạt động.
- Intent Engine hỗ trợ tiếng Việt và tiếng Anh.
- Entity Extraction và Temporal Parser.
- Context Engine hỗ trợ hội thoại nhiều lượt.
- Skill Registry kết nối các chức năng thực tế của Vault.
- Encrypted Long-term Memory.
- Preference Learning.
- Personality và Response Template Engine.
- Proactive Event Engine.
- Daily Digest.
- Memory Timeline.
- Local Task Scheduler.
- Activity Log.
- Permission Engine.

## Yêu cầu chất lượng

Mọi câu trả lời liên quan đến ảnh, album, trạng thái sao lưu và dung lượng phải lấy từ dữ liệu thực tế của ứng dụng.

Không sử dụng dữ liệu giả lập trong production.

Không tự xóa ảnh, không thay đổi khóa, không gửi dữ liệu cá nhân ra dịch vụ AI bên ngoài.

Không tạo background worker chạy liên tục. Tận dụng vòng đời và lịch xử lý hiện có của ứng dụng.

Module Dot phải có khả năng hoạt động khi Apple Vision không khả dụng.

## Mục tiêu tài nguyên

- Dung lượng module bổ sung không quá 5 MB.
- RAM bổ sung khi xử lý intent không quá 30 MB.
- Không có chi phí token.
- Không tải model LLM.
- Không làm giảm đáng kể hiệu năng thư viện ảnh.

## Quy trình phát triển

Đọc toàn bộ source liên quan trước khi sửa. Xác định interface có thể tái sử dụng. Viết test trước hoặc cùng lúc với từng chức năng.

Chạy flutter analyze, flutter test và kiểm thử hồi quy các chức năng Vault hiện tại.

Kiểm thử offline, nhiều Vault, dữ liệu lớn, quyền Photos bị thu hồi, background task bị ngắt và ứng dụng bị đóng đột ngột.

Chỉ đánh dấu chức năng hoàn thành khi đã có implementation thực tế và kết quả kiểm thử.

Cập nhật README, BRD, changelog và version sau mỗi mốc hoàn thành.

## **Kết luận sau khi phân tích source**

Tôi thay đổi đáng kể phương án BRD ban đầu:

| Kiến trúc cũ         | Kiến trúc mới                |
| -------------------- | ---------------------------- |
| Qwen3 Mini LLM       | Không cần LLM                |
| MobileCLIP bổ sung   | Tái sử dụng Apple Vision     |
| Multi-Agent phức tạp | Một Agent với nhiều Skill    |
| Vector Database      | Metadata và taxonomy hiện có |
| SQLCipher mới        | Tái sử dụng cơ chế KCV       |
| Home Node 24/7       | Xử lý ngay trong app         |
| Model hàng trăm MB   | Module Dart + JSON           |
| AI tổng quát         | AI chuyên biệt cho KCT Vault |

**Dot Mini không cần một bộ não mới. Nó cần khả năng sử dụng bộ não mà KCT Vault đã có.**

Nguồn tham chiếu chính đã đọc qua plugin GitHub: [README](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/README.md?utm_source=chatgpt.com), [SmartStore](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/smart_store.dart?utm_source=chatgpt.com), [Smart Jobs](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/smart_jobs.dart?utm_source=chatgpt.com), [Tags Engine](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/tags.dart?utm_source=chatgpt.com), [Portable Search](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/portable_search.dart?utm_source=chatgpt.com) và [Pubspec](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/pubspec.yaml?utm_source=chatgpt.com).

**Phạm vi đánh giá:** Tôi đã đọc các file AI chính và cấu trúc thư mục source trên nhánh yêu cầu, chưa kiểm tra toàn bộ implementation native Swift, chưa chạy test trên thiết bị thật và chưa xác minh commit SHA của HEAD. Các mục tiêu hiệu năng, dataset, tên nhánh và version mới là đề xuất thiết kế. Chưa thực hiện sửa source hoặc commit lên GitHub.

## Build 26

Bản thử nghiệm 0.8.1+26 phát triển trên nhánh feature/dot-mini từ mã đang chạy ở build 24 để giữ các nâng cấp sau 0.7.0. Tái sử dụng SmartScreen, SmartStore, bộ lọc ngày và taxonomy. Không thêm dịch vụ AI, model hoặc worker. Giao diện tiếng Việt nhận một số mẫu lệnh tiếng Việt và Anh. Bộ phân tích quy tắc dùng danh sách thao tác cho phép, chưa có điểm tin cậy hiệu chỉnh.

Trí nhớ dot/profile/v1 dùng memo KCV độc lập theo khóa. Lưu trọng số, tùy chọn, ngày chạy và tối đa 40 sự kiện. Không ghi nội dung hội thoại xuống đĩa. Khi tạm dừng Dot, nhật ký và sở thích vẫn có thể quản lý. Xóa trí nhớ ghi lại hồ sơ trống, giữ tùy chọn tạm dừng. Tạo album dùng hộp xác nhận và luồng đồng bộ rule mã hóa hiện có.

Tổng hợp khi mở Dot dựa trên ngày chụp và trạng thái phân loại trong chỉ mục Tìm ảnh. Kết quả đếm phụ thuộc phạm vi Photos và dữ liệu đã lập chỉ mục. Dấu sao lưu cục bộ không xác minh lại kho từ xa. Nhắc Chủ nhật chỉ chạy một lần khi mở Dot ngày đó. Lịch hệ thống của Kỷ niệm hoạt động độc lập. Chưa triển khai lịch tùy ý, quét lại ảnh qua hội thoại, đăng ký sự kiện nền đầy đủ hay trợ lý trên web. Chưa xác nhận ngân sách RAM, dung lượng riêng, pin và khả năng phục hồi sau ngắt đột ngột trên thiết bị thật.
