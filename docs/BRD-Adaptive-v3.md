Để KCT Vault thực sự thông minh dần theo thời gian, tôi đề xuất nâng cấp từ **AI nhận diện ảnh đơn thuần thành KCV Adaptive Intelligence Engine V3.0**.

Thay vì chỉ nhận diện ảnh có gì, AI cần hiểu mối liên hệ giữa ảnh, con người, địa điểm, sự kiện, thời gian và sở thích người dùng. Từ đó hình thành một hệ thống kiến thức cá nhân ngay trên thiết bị.

Không cần xây dựng LLM hàng tỷ tham số. Có thể kết hợp các model thị giác nhỏ với 15 nhóm thuật toán sau.

# **1. Kiến trúc AI thông minh thế hệ mới**

**Ảnh · Video · Metadata · Phản hồi**

### **01 — Perception Layer**

Nhận thức hình ảnh

Vision AI

Face AI

OCR

EXIF

Video AI

Embeddings

### **02 — Knowledge Layer**

Hình thành kiến thức

Knowledge Graph

Vector Index

Event Graph

People Graph

Temporal Index

Spatial Index

### **03 — Reasoning Layer**

Suy luận và liên kết

Semantic Reasoning

Event Discovery

Context Fusion

Pattern Mining

Memory Ranking

Query Planner

### **04 — Adaptive Learning Layer**

Tự cải thiện

Active Learning

Preference Learning

Feedback Loop

Confidence Calibration

Incremental Learning

Self Evaluation

AI Search

Smart Albums

Memories

Photo Assistant

AI Stories

Smart Reminders

Local-first · Offline · Encrypted · Không sử dụng AI Cloud API

# **2. Ma trận 15 thuật toán cần phát triển**

| ID     | Thuật toán                  | Năng lực bổ sung                      | Ưu tiên |
| ------ | --------------------------- | ------------------------------------- | ------- |
| ALG-01 | Multimodal Embedding        | Hiểu ngữ nghĩa ảnh và văn bản         | P0      |
| ALG-02 | Knowledge Graph             | Liên kết kiến thức cá nhân            | P0      |
| ALG-03 | Context Fusion              | Hiểu ảnh dựa trên nhiều nguồn dữ liệu | P0      |
| ALG-04 | Incremental Clustering      | Tự phân nhóm ảnh mới                  | P0      |
| ALG-05 | Semantic Hybrid Search      | Tìm kiếm thông minh                   | P0      |
| ALG-06 | Confidence Calibration      | Biết mức độ chắc chắn của AI          | P0      |
| ALG-07 | Active Learning             | Học từ người dùng sửa sai             | P1      |
| ALG-08 | Personalized Ranking        | Học sở thích cá nhân                  | P1      |
| ALG-09 | Temporal Reasoning          | Hiểu dòng thời gian                   | P1      |
| ALG-10 | Event Discovery             | Tự phát hiện sự kiện                  | P1      |
| ALG-11 | Pattern Mining              | Phát hiện quy luật lặp lại            | P1      |
| ALG-12 | Memory Intelligence         | Gợi nhắc đúng kỷ niệm                 | P1      |
| ALG-13 | Local RAG                   | Hỏi đáp về thư viện ảnh               | P2      |
| ALG-14 | Adaptive Prototype Learning | Học thêm nhãn mới                     | P2      |
| ALG-15 | Self Evaluation             | Tự đánh giá chất lượng AI             | P2      |

# **3. Knowledge Graph – Bộ não kiến thức cá nhân**

Đây là một trong những nâng cấp quan trọng nhất.

Thay vì lưu mỗi ảnh dưới dạng một bản ghi độc lập, hãy xây dựng mạng lưới liên kết giữa các thực thể.

Ví dụ đồ thị kiến thức được xây dựng từ một nhóm ảnh du lịch.

Các loại thực thể:

| Node       | Ý nghĩa        |
| ---------- | -------------- |
| Asset      | Ảnh hoặc video |
| Person     | Nhóm khuôn mặt |
| Place      | Địa điểm       |
| Event      | Sự kiện        |
| Object     | Đối tượng      |
| Topic      | Chủ đề         |
| Time       | Mốc thời gian  |
| Album      | Bộ sưu tập     |
| Memory     | Kỷ niệm        |
| Preference | Sở thích       |

Các mối quan hệ:

```
Photo → CONTAINS → Person
Photo → TAKEN_AT → Place
Photo → BELONGS_TO → Event
Photo → HAS_TAG → Topic
Person → APPEARS_WITH → Person
Event → OCCURRED_AT → Time
Memory → REFERENCES → Photo
User → PREFERS → Topic
```

Nhờ đó, AI có thể trả lời những câu hỏi phức tạp như:

- Tìm ảnh hai người này cùng đi Đà Lạt.
- Lần gần nhất tôi chụp ảnh ở biển là khi nào?
- Tìm những chuyến đi có cùng nhóm người.
- Tổng hợp ảnh sinh nhật qua các năm.
- Tìm những địa điểm tôi thường xuyên quay lại.

Không cần cài Neo4j hay database server. Có thể xây dựng Knowledge Graph bằng SQLite với bảng `nodes`, `edges` và các index phù hợp.

# **4. Multimodal Embedding – Hiểu ý nghĩa thay vì từ khóa**

Sử dụng model thị giác và văn bản tương thích như MobileCLIP hoặc CLIP bản nhẹ.

Ảnh và câu tìm kiếm được chuyển thành vector trong cùng không gian ngữ nghĩa.

**Image Encoder**

Ảnh phong cảnh biển

**Text Encoder**

“Một buổi chiều bên biển”

Câu tìm kiếm nằm gần các ảnh có nội dung tương đồng.

Công thức Cosine Similarity:

\\[ S(A,B)=\frac{A\cdot B}{\\|A\\|\\|B\\|} \\]

Nhờ đó, người dùng có thể tìm ảnh bằng câu mô tả ngay cả khi ảnh chưa được gán hashtag tương ứng.

Để hỗ trợ tiếng Việt tốt, cần kiểm chứng khả năng đa ngôn ngữ của model hoặc bổ sung bộ ánh xạ từ vựng Việt–Anh local.

# **5. Context Fusion – Suy luận dựa trên ngữ cảnh**

Một ảnh riêng lẻ đôi khi không đủ thông tin để AI phân loại chính xác.

Ví dụ, model chỉ nhận diện được:

```
Ảnh 001: Bánh kem
Ảnh 002: Nến
Ảnh 003: Bóng bay
Ảnh 004: Nhiều người
Ảnh 005: Quà tặng
```

Nếu các ảnh được chụp gần nhau về thời gian và địa điểm, AI có thể đề xuất nhóm sự kiện:

```
{
  "event_type": "birthday_candidate",
  "suggested_tags": [
    "sinh_nhat",
    "tiec",
    "banh_kem"
  ],
  "evidence": [
    "cake",
    "candles",
    "balloons",
    "gifts"
  ],
  "requires_confirmation": true
}
```

### **Công thức tổng hợp ngữ cảnh**

\\[ C=\frac{\sum_i w_i s_i m_i}{\sum_i w_i m_i} \\]

Trong đó \\(s_i\\) là điểm tín hiệu, \\(w_i\\) là trọng số và \\(m_i\\) xác định tín hiệu có khả dụng hay không.

Nội dung ảnh

35%

Ngữ cảnh thời gian

20%

Địa điểm

15%

Nhóm khuôn mặt

15%

Hashtag liên quan

10%

Phản hồi người dùng

5%

Trọng số khởi tạo đề xuất, cần hiệu chỉnh bằng dữ liệu kiểm thử.

AI có thể tận dụng ngữ cảnh của nhiều ảnh để bổ sung thông tin cho ảnh riêng lẻ, nhưng phải phân biệt nhãn suy luận và nhãn đã xác nhận.

# **6. Adaptive Prototype Learning – Tự học thêm kiến thức mới**

Đây là thuật toán giúp app học thêm các khái niệm cá nhân mà model ban đầu không biết.

Ví dụ, người dùng gán một số ảnh là:

- Nhà tôi.
- Công ty.
- Xe của tôi.
- Quán cà phê quen.
- Đồ chơi của con.

AI lưu vector đại diện cho từng khái niệm.

\\[ P\_{\text{new}}=(1-\alpha)P\_{\text{old}}+\alpha E \\]

Sau đó chuẩn hóa vector trước khi so sánh.

Trong đó:

- \\(P\\): vector đại diện của khái niệm.
- \\(E\\): vector ảnh mới đã được xác nhận.
- \\(\alpha\\): tốc độ học.

### **Minh họa cơ chế học khái niệm mới**

Số ảnh đã xác nhận

**5 ảnh**

Tốc độ cập nhật vector

**0.15**

Mô phỏng trực quan, không phải kết quả huấn luyện model hoặc độ chính xác thực tế.

Nên lưu nhiều prototype cho một nhãn để hỗ trợ các góc chụp, ánh sáng và bối cảnh khác nhau.

Cách này không cần huấn luyện lại toàn bộ neural network.

# **7. Active Learning – Học từ những lần AI đoán sai**

Khi AI không chắc chắn, ứng dụng có thể hỏi người dùng xác nhận một cách có chọn lọc.

**AI nhận diện ảnh**

## **≥ 90%**

Tự gán nhãn

## **60–90%**

Đề xuất xác nhận

## **Dưới 60%**

Chưa xác định

**Người dùng xác nhận hoặc sửa nhãn**

**Cập nhật kiến thức local**

Prototype · Preference · Confidence · Rules

Các ngưỡng trên chỉ là ví dụ khởi tạo cho phân loại nội dung thông thường, không dùng chung cho nhận diện khuôn mặt. Điểm confidence của model phải được hiệu chỉnh trước khi áp dụng.

Mỗi lần người dùng sửa sai, hệ thống cần lưu lại dữ liệu phản hồi, cập nhật prototype, tìm các ảnh tương tự có khả năng bị gán sai và đề xuất sửa hàng loạt.

Không tự động lan truyền nhãn sai sang toàn bộ thư viện.

# **8. Personalized Ranking – Học sở thích cá nhân**

AI ghi nhận các hành động để hiểu nội dung nào được người dùng ưu tiên.

| Hành động           | Điểm đề xuất       |
| ------------------- | ------------------ |
| Đánh dấu yêu thích  | +10                |
| Lưu kỷ niệm         | +8                 |
| Tự tạo album        | +6                 |
| Chia sẻ ảnh         | +5                 |
| Xem lại nhiều lần   | +3                 |
| Xem hết Memory      | +2                 |
| Bỏ qua Memory       | -1                 |
| Không thích đề xuất | -10                |
| Yêu cầu ẩn nội dung | Loại trừ tuyệt đối |

Cập nhật điểm bằng Exponential Moving Average:

\\[ W\_{t+1}=(1-\alpha)W_t+\alpha R_t \\]

Kết hợp với Time Decay để sở thích cũ không ảnh hưởng mãi mãi.

\\[ W(t)=W_0e^{-\lambda t} \\]

25%50%75%100%125%Ban đầu1 tháng2 tháng3 tháng4 tháng5 tháng6 tháng

Minh họa sự suy giảm trọng số nếu không có tương tác mới.

Nhờ đó, Memories được cá nhân hóa theo từng người dùng thay vì tất cả đều nhận cùng một kiểu gợi nhắc.

# **9. Pattern Mining – Phát hiện quy luật trong thư viện**

Sử dụng các thuật toán Apriori, FP-Growth hoặc Sequential Pattern Mining để tìm các mẫu xuất hiện lặp lại.

| Mẫu phát hiện                             | Ứng dụng                 |
| ----------------------------------------- | ------------------------ |
| Nhiều ảnh biển vào mùa hè                 | Gợi ý kỷ niệm mùa hè     |
| Một nhóm người thường xuất hiện cùng nhau | Tạo bộ sưu tập theo nhóm |
| Một địa điểm được chụp nhiều lần          | Timeline địa điểm        |
| Ảnh bánh kem vào cùng thời điểm mỗi năm   | Gợi ý sự kiện định kỳ    |
| Một chủ đề được yêu thích nhiều           | Ưu tiên Smart Album      |
| Ảnh cùng đối tượng qua nhiều năm          | Then and Now             |

AI chỉ nên đưa ra giả thuyết dựa trên mẫu dữ liệu, không tự khẳng định quan hệ gia đình, tình cảm hoặc lịch trình cá nhân khi chưa được xác nhận.

# **10. Hybrid Search – Tìm kiếm đa tầng**

Không nên sử dụng duy nhất Vector Search hoặc tìm kiếm hashtag.

Kết hợp nhiều phương pháp:

| Search Engine      | Trách nhiệm          |
| ------------------ | -------------------- |
| SQLite FTS5        | Tìm kiếm từ khóa     |
| BM25               | Xếp hạng từ khóa     |
| Vector Search      | Tìm theo ngữ nghĩa   |
| Knowledge Graph    | Tìm theo mối quan hệ |
| Temporal Search    | Tìm theo thời gian   |
| Spatial Search     | Tìm theo địa điểm    |
| Face Search        | Tìm theo nhóm người  |
| OCR Search         | Tìm chữ trong ảnh    |
| Preference Ranking | Cá nhân hóa kết quả  |

Ví dụ người dùng nhập:

**"Tìm ảnh đi biển với người A khoảng 3 năm trước, có cảnh hoàng hôn."**

AI chuyển thành Query Plan:

```
{
  "intent": "search_photos",
  "filters": {
    "person_ids": ["person_a"],
    "date_range": {
      "relative_years_ago": 3
    }
  },
  "semantic_query": "beach sunset",
  "preferred_tags": [
    "bien",
    "hoang_hon"
  ],
  "sort": "relevance",
  "limit": 100
}
```

Sau đó thực hiện truy vấn kết hợp và xếp hạng bằng Reciprocal Rank Fusion hoặc Weighted Ranking.

# **11. Local RAG – Trợ lý hỏi đáp về ảnh**

Bổ sung chức năng **Ask KCT Vault**.

## **Ask KCT Vault**

Local AI

Năm 2024 tôi có bao nhiêu chuyến đi Đà Lạt?

AI tìm thấy 3 nhóm sự kiện phù hợp trong thư viện.

**Tháng 2/2024**

124 ảnh

**Tháng 7/2024**

86 ảnh

**Tháng 12/2024**

215 ảnh

Minh họa câu trả lời dựa trên dữ liệu giả định.

Kiến trúc xử lý:

```
User Question
      ↓
Intent Parser
      ↓
Query Planner
      ↓
Knowledge Graph + SQLite + Vector Search
      ↓
Evidence Collection
      ↓
Local Reasoning
      ↓
Answer + Related Photos
```

Giai đoạn đầu có thể sử dụng Intent Parser, Rule Engine và Template Engine bằng Dart. Sau này bổ sung small local LLM nếu thiết bị đủ khả năng.

# **12. Self Evaluation – AI tự kiểm tra chất lượng**

AI cần có cơ chế đánh giá chính mình thay vì chỉ tăng số lượng hashtag.

| Chỉ số                    | Ý nghĩa                                     |
| ------------------------- | ------------------------------------------- |
| Classification Precision  | Tỷ lệ nhãn AI gán đúng                      |
| Classification Recall     | Khả năng tìm đủ ảnh đúng                    |
| Search Recall\@10         | Khả năng đưa ảnh phù hợp vào 10 kết quả đầu |
| Search nDCG\@10           | Chất lượng thứ tự kết quả                   |
| Face Cluster Purity       | Độ chính xác nhóm khuôn mặt                 |
| Event F1 Score            | Độ chính xác phân nhóm sự kiện              |
| Correction Rate           | Tỷ lệ người dùng phải sửa                   |
| Unknown Rate              | Tỷ lệ ảnh chưa nhận diện                    |
| Memory Save Rate          | Tỷ lệ kỷ niệm được lưu                      |
| Notification Dismiss Rate | Tỷ lệ thông báo bị bỏ qua                   |

Sử dụng tập dữ liệu đã được xác nhận làm bộ kiểm thử local.

Khi cập nhật thuật toán hoặc model mới, so sánh với baseline cũ. Nếu chất lượng suy giảm đáng kể thì rollback cấu hình hoặc model, không ghi đè kiến thức đã được người dùng xác nhận.

# **13. Vòng lặp tự nâng cấp trí thông minh**

Mỗi khi có ảnh mới hoặc người dùng tương tác, hệ thống có thể cập nhật kiến thức, vector đại diện, trọng số sở thích và các mối quan hệ.

Đây là quá trình học tăng dần (Incremental Learning), không đồng nghĩa với việc tự huấn luyện lại toàn bộ model thị giác.

# **14. Ước tính tài nguyên AI local**

Ví dụ sử dụng embedding 512 chiều, lưu bằng Float16:

### **Ước tính dung lượng Vector Database**

Số lượng ảnh

**20.000**

Số chiều vector

256512768

Định dạng lưu vector

Int8 — 1 byte

Float16 — 2 bytes

Float32 — 4 bytes

Dung lượng vector thô

# **20.48 MB**

Chưa bao gồm model AI, database overhead, face embeddings, vector index, thumbnail và metadata.

Không nhất thiết phải có hàng GB bộ nhớ chỉ để lưu kiến thức của thư viện ảnh.

# **15. Lộ trình nâng cấp**

V3.0

**Knowledge Foundation**

Embedding, Knowledge Graph, Hybrid Search, Context Fusion.

V3.1

**Self-learning**

Active Learning, Prototype Learning, Feedback Engine, Confidence Calibration.

V3.2

**Memory Intelligence**

Event Discovery, Pattern Mining, Temporal Reasoning, Personalized Memories.

V3.3

**Photo Assistant**

Local RAG, Query Planner, hỏi đáp bằng ngôn ngữ tự nhiên.

V3.4

**Adaptive Intelligence**

Self Evaluation, benchmark, model versioning, tự điều chỉnh trọng số và tối ưu tài nguyên.

# **16. Master Prompt giao AI lập trình**

# KCT VAULT – ADAPTIVE INTELLIGENCE ENGINE V3.0

Hãy nâng cấp KCT Vault từ ứng dụng quản lý ảnh sử dụng AI nhận diện đơn thuần thành một hệ thống Adaptive Personal Photo Intelligence hoạt động hoàn toàn local.

## Mục tiêu

Xây dựng AI có khả năng nhận thức, ghi nhớ, liên kết kiến thức, suy luận, tìm kiếm, cá nhân hóa và học từ phản hồi người dùng.

## Các thuật toán bắt buộc triển khai

1. Multimodal Image and Text Embedding.
2. Personal Knowledge Graph.
3. Multi-source Context Fusion.
4. Incremental Image Clustering.
5. Hybrid Semantic Search.
6. Confidence Calibration.
7. Active Learning.
8. Personalized Ranking.
9. Temporal Reasoning.
10. Event Discovery.
11. Sequential Pattern Mining.
12. Memory Intelligence.
13. Local Retrieval Augmented Generation.
14. Adaptive Prototype Learning.
15. Self Evaluation Engine.

## Các module cần xây dựng

- Intelligence Engine.
- Knowledge Graph Engine.
- Semantic Vector Engine.
- Context Reasoning Engine.
- Query Planner.
- Incremental Learning Engine.
- Prototype Learning Engine.
- Feedback Engine.
- Confidence Engine.
- Pattern Discovery Engine.
- Personalization Engine.
- Memory Intelligence Engine.
- Local Photo Assistant.
- AI Evaluation Engine.

## Yêu cầu dữ liệu

Bổ sung các bảng dữ liệu tương thích với schema hiện tại:

- knowledge_nodes
- knowledge_edges
- image_embeddings
- concept_prototypes
- learning_samples
- user_feedback
- ai_predictions
- ai_corrections
- confidence_calibration
- preference_weights
- discovered_patterns
- reasoning_evidence
- model_registry
- ai_evaluation_runs
- ai_job_queue

Mỗi kết quả suy luận phải có nguồn dữ liệu, confidence, model version và trạng thái xác nhận.

Phân biệt rõ dữ liệu quan sát trực tiếp, dữ liệu suy luận và dữ liệu do người dùng xác nhận.

## Cơ chế học

Khi người dùng sửa hashtag, xác nhận nhóm khuôn mặt, đặt tên khái niệm hoặc chỉnh sửa album:

1. Lưu feedback.
2. Cập nhật prototype tương ứng.
3. Cập nhật knowledge graph.
4. Cập nhật preference weights.
5. Tìm các ảnh liên quan.
6. Đề xuất sửa các kết quả có khả năng sai.
7. Đánh giá chất lượng sau cập nhật.
8. Lưu phiên bản kiến thức mới.

Không tự động sử dụng prediction chưa xác nhận làm ground truth.

Không cho phép feedback sai lan truyền không kiểm soát.

Không ghi đè dữ liệu người dùng đã xác nhận.

## Yêu cầu kỹ thuật

- Flutter và Dart.
- Local-first.
- Không backend riêng.
- Không AI Cloud API.
- Không gửi ảnh ra ngoài để inference.
- SQLite và Drift hoặc database adapter hiện tại.
- Local vector index.
- Local knowledge graph.
- Hỗ trợ incremental indexing.
- Hỗ trợ checkpoint và resume.
- Hỗ trợ model versioning.
- Hỗ trợ rollback.
- Hỗ trợ capability detection trên từng nền tảng.
- Không block UI thread.
- Tối ưu RAM, CPU, GPU, pin và dung lượng.
- Kiểm tra giấy phép model trước khi phân phối.

## Yêu cầu bảo mật

- Mã hóa metadata AI trước khi đồng bộ GitHub.
- Không lưu thông tin nhạy cảm dưới dạng plaintext trong repository.
- Face embeddings mặc định chỉ lưu local.
- Không suy luận danh tính thật hoặc thông tin nhạy cảm không được người dùng cung cấp.
- Không tự động tạo nhãn quan hệ cá nhân chưa được xác nhận.
- Hỗ trợ xóa kiến thức đã học.
- Hỗ trợ reset personalization.
- Tôn trọng toàn bộ privacy exclusions của Memories.

## Quy trình triển khai

1. Kiểm tra source code và kiến trúc hiện tại.
2. Tạo nhánh mới feature/adaptive-intelligence-v3.
3. Đo baseline chất lượng AI hiện tại.
4. Kiểm tra các model và module đã tồn tại.
5. Tái sử dụng tối đa code hiện tại.
6. Thiết kế database migration.
7. Triển khai theo thứ tự dependency.
8. Viết unit test và integration test.
9. Benchmark với thư viện 1.000, 10.000 và 50.000 ảnh.
10. Kiểm tra security và privacy.
11. Kiểm tra regression của Gallery, Backup, Restore và Memories.
12. Build các nền tảng hỗ trợ.
13. Commit từng nhóm chức năng đã hoàn thiện.
14. Cập nhật README, BRD, CHANGELOG và AI Architecture.

## Definition of Done

AI phải chứng minh được:

- Tìm ảnh theo ngữ nghĩa thay vì chỉ từ khóa.
- Liên kết được ảnh, người, địa điểm và sự kiện.
- Học được khái niệm mới từ ảnh người dùng xác nhận.
- Cải thiện kết quả sau phản hồi trên tập kiểm thử độc lập.
- Phát hiện được các nhóm sự kiện.
- Tạo Memories cá nhân hóa.
- Hỏi đáp về thư viện ảnh dựa trên bằng chứng.
- Biết từ chối kết luận khi dữ liệu không đủ.
- Hoạt động offline với dữ liệu sẵn có.
- Không sử dụng AI API trả phí.
- Không làm mất dữ liệu cũ.
- Không giả lập kết quả AI.
- Có báo cáo benchmark trước và sau nâng cấp.

Không báo hoàn thành chỉ vì đã tạo UI hoặc class rỗng. Mỗi thuật toán phải có implementation thực tế, test và kết quả đánh giá.

Mục tiêu cuối cùng là tạo ra bộ não kiến thức ảnh cá nhân có khả năng thích nghi và cải thiện theo thời gian mà không cần gửi dữ liệu riêng tư lên dịch vụ AI bên ngoài.

**Ưu tiên đầu tư lớn nhất nên là Knowledge Graph + Multimodal Embedding + Adaptive Prototype Learning.** Ba thành phần này tạo nền tảng để toàn bộ Search, Smart Album, Memories và Photo Assistant cùng trở nên thông minh hơn, thay vì mỗi chức năng phải phát triển một bộ AI riêng.

Các công thức, trọng số, ngưỡng nhận diện và model trong đề xuất này là baseline thiết kế. Tôi chưa kiểm tra source code hiện tại hoặc benchmark trên iPhone thực tế, vì vậy AI Coding Agent cần xác minh khả năng tương thích trước khi triển khai.

## Trạng thái triển khai

Xem [kiến trúc và benchmark V3](AI-Architecture.md) để phân biệt phần đã chạy với yêu cầu còn mở.
