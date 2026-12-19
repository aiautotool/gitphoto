# **BRD – KCT Vault Intelligent UI/UX 2.0**

Tôi định hướng lần nâng cấp này cho **toàn bộ KCT Vault**, không chỉ riêng màn hình Dot Mini.

Mục tiêu là biến KCT Vault từ ứng dụng sao lưu ảnh mã hóa thành một thư viện ảnh cá nhân thông minh, có khả năng tự tổ chức, tìm kiếm, gợi nhớ kỷ niệm và chủ động hỗ trợ người dùng. Giao diện cần hiện đại như Apple Photos, có sự thông minh của Google Photos, nhưng AI chạy local và dữ liệu vẫn thuộc quyền kiểm soát của người dùng.

Nguyên tắc quan trọng nhất: **AI càng thông minh thì giao diện càng phải đơn giản.** Không đưa hàng loạt công cụ kỹ thuật, thông số AI và cấu hình lên màn hình chính.

## **1. Phân tích lại source hiện tại**

Đã đọc lại qua plugin GitHub nhánh `feature/local-photo-ai`, phiên bản **0.7.0+12**.

| File                                                                                                                                       | Số dòng | Vai trò                              |
| ------------------------------------------------------------------------------------------------------------------------------------------ | ------- | ------------------------------------ |
| [gallery.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/gallery.dart?utm_source=chatgpt.com)                 | 856     | Thư viện, album, xem ảnh, điều hướng |
| [smart_screen.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/smart_screen.dart?utm_source=chatgpt.com)       | 882     | AI, tìm kiếm, nhãn, album thông minh |
| [portable_search.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/portable_search.dart?utm_source=chatgpt.com) | 275     | Tìm kiếm và quản lý nhãn Vault       |
| [backup.dart](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/lib/backup.dart?utm_source=chatgpt.com)                   | 225     | Xử lý dữ liệu sao lưu                |
| [pubspec.yaml](https://github.com/aiautotool/gitphoto/blob/feature/local-photo-ai/pubspec.yaml?utm_source=chatgpt.com)                     | 33      | Dependencies và phiên bản            |

### **Những vấn đề về trải nghiệm người dùng**

| Hiện trạng trong source                          | Hướng cải thiện                             |
| ------------------------------------------------ | ------------------------------------------- |
| 4 tab: Thư viện, Album, Sao lưu, Cài đặt         | Điều hướng theo nhu cầu sử dụng ảnh         |
| AI nằm trong SmartScreen và mục cài đặt          | Đưa AI vào trải nghiệm hằng ngày            |
| Album thông minh và tìm kiếm dùng chung màn hình | Tách trải nghiệm, dùng chung engine         |
| Có SmartScreen và PortableSearch                 | Đồng nhất giao diện và mô hình truy vấn     |
| Bộ lọc Tất cả / iPhone / GitHub                  | Đưa vào menu lọc phụ                        |
| Hiển thị hashtag và phần trăm confidence         | Chỉ hiện thông số kỹ thuật khi xem chi tiết |
| Công cụ kiểm thử thủ công trong cài đặt          | Chuyển vào Developer Mode                   |
| Người dùng chủ động tìm ảnh                      | Bổ sung gợi ý ảnh theo ngữ cảnh             |
| Chưa có màn hình khám phá ký ức                  | Xây dựng Memories                           |
| Chưa có trợ lý hội thoại                         | Tích hợp Dot Mini                           |

Hai file `gallery.dart` và `smart_screen.dart` đang đảm nhiệm nhiều nhóm chức năng. Nếu tiếp tục bổ sung trực tiếp Dot, Memories, AI Dashboard vào hai file này thì việc bảo trì sẽ ngày càng khó.

Nên tái cấu trúc lớp giao diện theo từng feature, nhưng giữ nguyên các engine sao lưu, mã hóa và phân loại ảnh đang hoạt động.

## **2. Design concept – KCT Vault Liquid Intelligence**

Phong cách thiết kế đề xuất:

[Apple ra mắt iOS 18: Tối ưu Home Screen, Control Center, tích hợp AI mạnh mẽ nhờ Apple Intelligence](https://images.openai.com/static-rsc-4/9at2p-uMRPPB25WUi7WCNUEhm0wkp62AGS20YlSyLJ8WP1GTvvUTMGQtihSu1D6lwzh_7-FFEdOhYPmy2RFqq-KMlDvsUvfS5MCMpLDupqFVM0A9tL0-7w9Nl4kcZveW3pxJo-STKZuXnN--czAr7JX9a9qEWCS9BoRttjUziAg?purpose=inline)

**Apple Photos**

Ảnh là trung tâm của giao diện.

[Google Fotos incorpora nuevas mejoras: los detalles, uno por uno - Forbes Argentina](https://images.openai.com/static-rsc-4/Z7Gndf7wxM0oE7KCUyzr-ITsfPXsr5ONDqccBkzl0eYNdoRZpfRkNMP7XMigGfWN-xUe71_FjtyONeIEC7zaXlhhnvWsdxoM94MzWlu0KOj4ykrHfsR9EEcCWIArOqfJPKhQc5lYmYEKgABtw_K0N9ILbZwJq3BV4KIX8qmnsZc?purpose=inline)

**Google Photos**

Tổ chức ảnh và gợi nhớ kỷ niệm.

[iOS 26: a closer look at the new Liquid Glass redesign - PhoneArena](https://images.openai.com/static-rsc-4/G0wkhbFf2TT-L27ocsCwqNVkzBjBVhKJrwDVosI_TcSMjlK-p-Kz7_a561tPWDja7ZqlDamQ8-AB91JU2XOPJ50ZAPWUXyyXbsOOS2mkpN1wy6MqE3FTqv3-0Tuwa7bj-L8clf3d7cGLOo7VCxV2HAj7DHP3wAKeO4dboQo_VtU?purpose=inline)

**Liquid Glass**

Điều hướng nổi, trong suốt, tinh tế.

[Sakshi Kohli - Fireflies AI Voice Agent](https://images.openai.com/static-rsc-4/Jo9vtK1cGFmKGnpENhRxHpsqt5nDc77jddmYAIDvZRms_rF4XL3buglVvLkg1IcG9AaAchqICKJJYLXm9-Ou7FEZKLxII7bTeAn9pB8S_KAMQDBpN7uP6PtGfjSf2OF82O1LtH9opMINCopOTaGfSs4VidaNTQKlPGONvENjhT8?purpose=inline)

**AI Companion**

Trợ lý AI có nhận diện riêng.

Không sao chép nguyên mẫu ứng dụng khác. KCT Vault cần có bộ nhận diện riêng, với màu tím xanh nhẹ dành cho AI và màu trung tính dành cho thư viện ảnh.

## **3. Prototype giao diện mới**

Bản mô phỏng dưới đây có thể chuyển qua lại giữa các tab, thử tìm kiếm và tương tác với Dot. Toàn bộ ảnh, số liệu và phản hồi trong prototype là dữ liệu minh họa.

14:56

KCT VAULT

# **Thư viện**

2.486 ảnh · 186 video

&#x20;Đã bảo vệ

Tất cảBiểnDu lịchCà phêThiên nhiênGia đình

**Dot đã tìm thấy một kỷ niệm**

Mùa hè của bạn, 2 năm trước

Xem kỷ niệm

### **Gần đây**

Tháng 12, 2026

ẢnhBộ sưu tậpKỷ niệmDotVault

# **4. Thiết kế lại hệ thống điều hướng**

Đề xuất thay 4 tab hiện tại bằng 5 tab mới.

| Tab         | Chức năng chính                       |
| ----------- | ------------------------------------- |
| Photos      | Thư viện ảnh và tìm kiếm              |
| Collections | Album thủ công và album AI            |
| Memories    | Kỷ niệm, timeline, câu chuyện         |
| Dot         | Trợ lý thông minh local               |
| Vault       | Sao lưu, bảo mật, dung lượng, cài đặt |

Cài đặt không cần chiếm một tab riêng. Người dùng có thể truy cập từ Vault hoặc biểu tượng tài khoản.

# **5. Smart UI – Giao diện tự thích nghi**

Đây nên là một engine độc lập, không cần LLM. Nó quyết định nội dung nào nên hiển thị dựa trên trạng thái thư viện và hành vi sử dụng.

Hành vi người dùng

Trạng thái sao lưu

Metadata hình ảnh

Thời gian và sự kiện

**Smart UI Engine**

Context · Ranking · Rules · Preferences

Gợi ý tìm kiếm

Album phù hợp

Kỷ niệm nổi bật

Hành động nhanh

### **BRD-UI-001: Contextual Home**

| Ngữ cảnh                      | Giao diện tự thích nghi              |
| ----------------------------- | ------------------------------------ |
| Vừa chụp nhiều ảnh            | Gợi ý xem ảnh mới                    |
| Vừa kết thúc chuyến đi        | Gợi ý tạo album                      |
| Thường xuyên xem ảnh gia đình | Ưu tiên bộ sưu tập gia đình          |
| Đến ngày kỷ niệm              | Hiển thị thẻ ký ức                   |
| Sao lưu thất bại              | Hiện cảnh báo có hành động khắc phục |
| Không có gì bất thường        | Chỉ hiển thị thư viện ảnh            |
| Không có mạng                 | Hiện trạng thái offline nhỏ gọn      |
| Vault đang khóa               | Ẩn toàn bộ dữ liệu nhạy cảm          |

Không tự ý thay đổi vị trí các tab hoặc chức năng chính. AI chỉ điều chỉnh nội dung gợi ý để tránh khiến người dùng mất phương hướng.

### **BRD-UI-002: Universal Smart Search**

Tìm kiếm phải trở thành một chức năng thống nhất, thay vì người dùng phải biết ảnh nằm ở iPhone hay GitHub.

| Câu tìm kiếm                  | Cách xử lý                       |
| ----------------------------- | -------------------------------- |
| Ảnh biển năm ngoái            | Nhãn + thời gian                 |
| Ảnh cà phê tháng trước        | Nhãn + khoảng ngày               |
| Video chưa sao lưu            | Loại file + trạng thái           |
| Ảnh chưa phân loại            | Trạng thái AI                    |
| Ảnh biển nhưng không có video | Nhãn + điều kiện loại trừ        |
| Ảnh giống bức này             | Feature embedding – nâng cấp sau |
| Ảnh của một người             | Face clustering – nâng cấp sau   |

Tái sử dụng `tags.dart`, `smart_store.dart`, `smart_screen.dart` và `portable_search.dart` thông qua một Search Service thống nhất.

Kết quả cần hiển thị dạng lưới ảnh, không chỉ là danh sách tên file.

# **6. Thiết kế nâng cấp màn hình xem ảnh**

[Beautiful sunset over the sea with a view at palms](https://images.openai.com/static-rsc-4/WFWu9lgmeQ93UGrHS6V-WOQ19v8m1e0JcuC261L1_3g0OetsruzOU8GJUcV4OUtb90L1X4lho-mTLN8aVXF8nqJkxvE8IBDuyOU_deGRYyVp962R0qrAMWO48-Kji78NtKl1jNIyl1AejBhk6c3CUR3yfAlLolKkQ5OK7SfM4w5kqDd3g8vsnSApVS1ztqdH?purpose=inline)

**Thông tin ảnh**

12 tháng 7, 2024

\#biển

\#du lịch

\#hoàng hôn

&#x20;Đã xác minh bản sao

**Immersive Photo Viewer**

Ảnh chiếm tối đa không gian màn hình. Thanh công cụ tự ẩn khi không sử dụng.

Vuốt lên để xem metadata, nhãn AI, dung lượng và trạng thái sao lưu.

Nhấn biểu tượng Dot để mở hành động thông minh liên quan trực tiếp đến ảnh.

Dot Actions

Tìm ảnh tương tự

Gợi ý hashtag

Thêm vào album

Xem ảnh cùng ngày

Kiểm tra bản sao

Yêu cầu giữ nguyên các chức năng zoom, phát video, xem ảnh từ xa và kiểm tra bản sao của `Viewer`, `Photo`, `Movie` và `CloudMark` hiện tại.

# **7. Memories Intelligence**

Đây là nhóm chức năng giúp người dùng có lý do mở KCT Vault hằng ngày, thay vì chỉ mở khi cần sao lưu.

[Simplebook ( una foto x pág.)  – Photobookimport](https://images.openai.com/static-rsc-4/ROENAHcW98nyr4vPpha0yR2VT2dwqxnnOa8lOax6CFLngVevAnK3RKjQmWzP1q7twoF0q2ySaQKlkT8uSdHHcfjjRloC_I_-N3EM29jgdHI4FCtMnucfNR3JshwSeESAU9b9XZRhMg3MKoLrkMz14jUMekJNGoTjjJ0AiqNWFsk?purpose=inline)

**On This Day**

Ngày này những năm trước.

[越南自由行必看｜河內、胡志明上網怎麼辦？越南 eSIM 推薦 - 173SIM](https://images.openai.com/static-rsc-4/kcPJdJpBTYZ2pyx3pf71rQo8YxhtSZJI54-4lhk_oVo7NQNxxq1-ZsT86i4e3O9OBZNchyKAVDufInzNy1vDJm3vkfo-o8zymw3Srm4s77RZIa9_phKyXEzvzzfJQof-0SuN2NFgNXQ0rQEZhBiwlQG1Es_NnAThISnvxz7QFZI?purpose=inline)

**Trip Stories**

Tự nhóm các chuyến đi.

[How Memory Books Preserve Family Legacies: A Kindred Tales Guide](https://images.openai.com/static-rsc-4/Df_OZXBU8QsQYZ3YSBUpE91gCw2fV4VqReTmI31NKb9caJBqg63sCivdbJ9xL8SVRGFT6aFd80hbylXeUbNNkBp4vffKjXdUzugYdL2y0zdEBg5W6bzEo1UpPOzerisJaxFHbhQ-w3EK43wBTIFFzbWqUDXaBjF4wM-eMntLCD0?purpose=inline)

**Life Highlights**

Những khoảnh khắc nổi bật.

[Restore Old Family Photos with AI in Minutes](https://images.openai.com/static-rsc-4/yW34sycxLQRPKtVR_8UkxQsMtNR8-7pleEmi72kxYdz0yO95eS76FAdny5kTzbJH6SwH3mSEvRfBi_ZeUpeGG6yiTW08_3ErnA9wp_t3ZOXxFjNJZAVHYNQ8AMw2PwUjqkqQUOMQPI_LVuuPvYjuK3xtOr3T0kUGQmGCigHB3rU?purpose=inline)

**Rediscover**

Những bức ảnh lâu rồi chưa xem.

| ID     | Yêu cầu           | Thuật toán                    |
| ------ | ----------------- | ----------------------------- |
| MEM-01 | Ngày này năm xưa  | So khớp ngày, tháng           |
| MEM-02 | Tổng kết tuần     | Nhóm theo thời gian           |
| MEM-03 | Tổng kết năm      | Xếp hạng và lấy mẫu đa dạng   |
| MEM-04 | Chuyến đi         | Time clustering + GPS nếu có  |
| MEM-05 | Ảnh bị lãng quên  | Lịch sử xem ảnh               |
| MEM-06 | Kỷ niệm yêu thích | Preference score              |
| MEM-07 | Câu chuyện ảnh    | Nhóm theo thời gian và chủ đề |
| MEM-08 | Slideshow         | Hiệu ứng chuyển cảnh local    |
| MEM-09 | Ẩn kỷ niệm        | Exclusion rules               |
| MEM-10 | Thông báo kỷ niệm | Local notification            |

Không cần tạo thêm model AI cho phần lớn các chức năng này.

# **8. Smart Collections – Album thông minh thế hệ mới**

Source hiện tại đã có album dựa trên rule. Nên mở rộng thành hệ thống tự tổ chức ảnh.

| Loại album  | Nguồn dữ liệu                      |
| ----------- | ---------------------------------- |
| People      | Face clustering, khi được tích hợp |
| Places      | GPS metadata nếu có                |
| Trips       | Thời gian + vị trí                 |
| Food        | Apple Vision + taxonomy            |
| Documents   | Nhãn tài liệu                      |
| Screenshots | Metadata hệ điều hành              |
| Videos      | Media type                         |
| Favorites   | Trạng thái yêu thích               |
| Unsorted    | Ảnh chưa phân loại                 |
| My Topics   | Sở thích người dùng                |
| Smart Rules | Quy tắc SmartStore hiện tại        |

Album thông minh chỉ lưu tham chiếu đến ảnh, không tạo thêm bản sao vật lý gây tốn dung lượng.

# **9. AI Visual Intelligence – Nâng cấp khả năng hiểu ảnh**

Không nhất thiết bổ sung tất cả model ngay lập tức.

| Năng lực                 | Công nghệ đề xuất            | Ưu tiên |
| ------------------------ | ---------------------------- | ------- |
| Phân loại ảnh            | Apple Vision hiện có         | P0      |
| Nhận diện văn bản        | Apple Vision OCR             | P1      |
| Phát hiện khuôn mặt      | Apple Vision                 | P1      |
| Nhóm danh tính khuôn mặt | Face embedding model local   | P2      |
| Phát hiện ảnh trùng      | SHA-256                      | P1      |
| Ảnh gần giống nhau       | Perceptual Hash              | P1      |
| Tìm ảnh tương tự         | Vision Feature Print         | P2      |
| Phát hiện ảnh mờ         | Laplacian variance           | P2      |
| Chọn ảnh nổi bật         | Quality scoring              | P2      |
| Phân loại Android        | TFLite hoặc ML Kit on-device | P2      |

Cần phân biệt phát hiện khuôn mặt và nhận diện danh tính. Apple Vision phát hiện được khuôn mặt, nhưng không tự cung cấp một hệ thống nhận diện người hoàn chỉnh cho Vault.

# **10. Smart Ranking Engine**

Thay vì sắp xếp mọi thứ theo ngày, bổ sung cơ chế xếp hạng phù hợp cho Memories, Collections và gợi ý của Dot.

\\[ S=0.25R+0.25P+0.20Q+0.15N+0.15E \\]

| Thành phần | Ý nghĩa             |
| ---------- | ------------------- |
| R          | Mức độ liên quan    |
| P          | Sở thích người dùng |
| Q          | Chất lượng ảnh      |
| N          | Độ mới của gợi ý    |
| E          | Mức độ tương tác    |

Mô phỏng thuật toán xếp hạng ảnh

## **77.8/100**

Có thể đề xuất

Liên quan

85%

Sở thích

70%

Chất lượng ảnh

90%

Độ mới

60%

Tương tác

80%

Trọng số phải được hiệu chỉnh bằng dữ liệu kiểm thử, không được xem đây là công thức tối ưu đã được chứng minh. Chức năng sắp xếp ảnh theo thời gian vẫn giữ nguyên.

# **11. Design System thống nhất**

**KCT Design Language**

Dark

\#101115

Surface

\#202229

AI

\#8B7CF6

Secure

\#35B889

Light

\#F5F5F7

# **Your memories.**

## **Always yours.**

Private by design. Intelligent by nature.

Primary action

Secondary

&#x20;Đã bảo vệ

&#x20;Đang chờ

&#x20;Cần xử lý

| Thuộc tính    | Tiêu chuẩn đề xuất                               |
| ------------- | ------------------------------------------------ |
| Typography    | Font hệ thống SF Pro / Roboto                    |
| Spacing       | Hệ lưới 4–8–12–16–24–32                          |
| Card radius   | 16–24 dp                                         |
| Thumbnail gap | 2–4 dp                                           |
| Touch target  | Tối thiểu 44 dp, ưu tiên 48 dp Android           |
| Animation     | 180–350 ms                                       |
| Theme         | Light / Dark / System                            |
| Glass effect  | Chỉ áp dụng thanh điều hướng và overlay          |
| Accessibility | Dynamic text, screen reader, reduced motion      |
| Haptic        | Chọn ảnh, xác nhận, chuyển trạng thái quan trọng |

Không lạm dụng hiệu ứng blur trên từng thumbnail vì sẽ làm tăng chi phí render khi cuộn thư viện lớn.

# **12. Tái cấu trúc source Flutter**

Đề xuất cấu trúc mới theo từng feature:

```
lib/
├── app/
│   ├── app_shell.dart
│   ├── navigation.dart
│   └── theme_controller.dart
│
├── design_system/
│   ├── colors.dart
│   ├── typography.dart
│   ├── spacing.dart
│   ├── motion.dart
│   └── widgets/
│       ├── glass_navigation.dart
│       ├── smart_card.dart
│       ├── photo_tile.dart
│       ├── ai_orb.dart
│       ├── vault_status.dart
│       └── skeleton.dart
│
├── features/
│   ├── photos/
│   ├── collections/
│   ├── memories/
│   ├── search/
│   ├── viewer/
│   ├── dot/
│   ├── vault/
│   └── settings/
│
├── intelligence/
│   ├── smart_ui_engine.dart
│   ├── ranking_engine.dart
│   ├── context_engine.dart
│   ├── recommendation_engine.dart
│   └── preference_engine.dart
│
├── services/
│   ├── photo_service.dart
│   ├── search_service.dart
│   ├── collection_service.dart
│   └── vault_service.dart
│
└── Existing Core
    ├── smart_store.dart
    ├── smart_jobs.dart
    ├── tags.dart
    ├── catalog.dart
    ├── backup.dart
    ├── sync.dart
    └── kcv.dart
```

Không di chuyển hoặc viết lại toàn bộ core ngay. Các service mới đóng vai trò adapter để tái sử dụng source hiện tại, sau đó mới từng bước tách widget khỏi các màn hình lớn.

# **13. Roadmap nâng cấp**

V0.8.0 · P0

**Modern UI Foundation**

Design System, App Shell, navigation mới, Photos Grid, Photo Viewer.

V0.8.1 · P0

**Unified Smart Search**

Đồng nhất tìm kiếm local và Vault, bộ lọc tự nhiên, kết quả dạng ảnh.

V0.8.2 · P1

**Intelligent Collections**

Album tự động, taxonomy, rule engine, gợi ý tổ chức ảnh.

V0.8.3 · P1

**Memories**

Timeline, kỷ niệm, slideshow, ranking, local notifications.

V0.8.4 · P1

**Dot Mini**

Chat local, trí nhớ, hành động theo ngữ cảnh, trợ lý chủ động.

V0.8.5 · P2

**Visual Intelligence**

OCR, ảnh trùng, ảnh tương tự, nền tảng nhóm khuôn mặt.

V0.9.0 · P0

**Production Release**

Hoàn thiện iOS/Android, kiểm thử bảo mật, hiệu năng và hồi quy.

# **14. Tiêu chuẩn nghiệm thu UI/UX**

| STT | Mô tả kiểm thử           | Mong muốn                          | Yes/No |
| --- | ------------------------ | ---------------------------------- | ------ |
| 1   | Mở ứng dụng              | Thấy ảnh ngay nếu đã cấp quyền     |        |
| 2   | Cuộn thư viện 10.000 ảnh | Không tải toàn bộ ảnh gốc vào RAM  |        |
| 3   | Chuyển tab               | Giữ vị trí cuộn và trạng thái      |        |
| 4   | Tìm kiếm ảnh             | Hiển thị kết quả dạng thumbnail    |        |
| 5   | Tắt Internet             | Dùng được ảnh và metadata local    |        |
| 6   | Bật Dark Mode            | Tất cả màn hình đồng nhất          |        |
| 7   | Sao lưu đang chạy        | Vẫn xem ảnh bình thường            |        |
| 8   | Vault bị khóa            | Không lộ ảnh hoặc dữ liệu AI       |        |
| 9   | Tắt Dot                  | Không ảnh hưởng thư viện           |        |
| 10  | Tắt phân loại AI         | App vẫn hoạt động bình thường      |        |
| 11  | Nâng cấp từ bản cũ       | Không mất dữ liệu và khóa          |        |
| 12  | Xem ảnh từ GitHub        | Giữ nguyên quy trình giải mã       |        |
| 13  | AI không khả dụng        | Không làm crash giao diện          |        |
| 14  | Mở ảnh lớn hoặc video    | Quản lý bộ nhớ hợp lý              |        |
| 15  | Kiểm tra kết nối mạng    | Không phát sinh request tới AI API |        |

# **15. Master Prompt dành cho AI Developer**

# KCT Vault – Intelligent UI/UX 2.0

Repository: [https://github.com/aiautotool/gitphoto](https://github.com/aiautotool/gitphoto)

Baseline: feature/local-photo-ai

Tạo nhánh mới feature/intelligent-ui-v2 từ baseline đã xác minh.

## Mục tiêu

Nâng cấp toàn bộ giao diện KCT Vault thành ứng dụng quản lý ảnh cá nhân thông minh, hiện đại, có khả năng tự tổ chức dữ liệu và chủ động hỗ trợ người dùng.

Không biến ứng dụng thành dashboard kỹ thuật. Ảnh và kỷ niệm phải là nội dung trung tâm.

## Yêu cầu triển khai

1. Đọc toàn bộ source hiện tại, đặc biệt gallery.dart, smart_screen.dart, portable_search.dart, smart_store.dart, smart_jobs.dart, tags.dart, backup.dart và kcv.dart.
2. Xây dựng Design System dùng chung cho toàn bộ ứng dụng.
3. Thiết kế lại App Shell với 5 tab: Photos, Collections, Memories, Dot, Vault.
4. Hỗ trợ Light Mode, Dark Mode và System Mode.
5. Sử dụng thanh điều hướng nổi, hiệu ứng glass có kiểm soát.
6. Nâng cấp thư viện ảnh, thumbnail caching, lazy loading và Photo Viewer.
7. Đồng nhất các chức năng tìm kiếm thông qua Search Service.
8. Xây dựng Smart Collections dựa trên taxonomy và SmartStore hiện có.
9. Phát triển Memories Engine dựa trên metadata, thời gian, sở thích và lịch sử xem ảnh.
10. Xây dựng Smart UI Engine quyết định nội dung gợi ý theo ngữ cảnh.
11. Tích hợp Dot Mini theo BRD trước, sử dụng Dart thuần và JSON Dataset.
12. Dot có thể truy cập chức năng ứng dụng thông qua Skill Registry.
13. Tạo Preference Engine học từ hành vi và phản hồi.
14. Bổ sung OCR, phát hiện ảnh trùng và tìm ảnh gần giống theo từng giai đoạn.
15. Thiết kế lại Vault Dashboard, ưu tiên trạng thái bảo vệ và tiến độ sao lưu.
16. Chuyển cấu hình kỹ thuật và công cụ kiểm thử vào Developer Mode.
17. Hỗ trợ accessibility, responsive layout và native interaction.
18. Không sử dụng dữ liệu giả lập trong production.

## Ràng buộc

- Không gọi AI API bên ngoài.
- Không tích hợp LLM nặng.
- Tái sử dụng Apple Vision.
- Không thay đổi định dạng mã hóa hiện có.
- Không phá vỡ tính tương thích dữ liệu cũ.
- Không ghi dữ liệu nhạy cảm dạng plaintext.
- Không tự động xóa ảnh.
- Không viết lại toàn bộ ứng dụng từ đầu.
- Không tạo album bằng cách nhân bản file ảnh.
- Không làm giảm đáng kể hiệu năng cuộn thư viện.
- Không cam kết background processing liên tục trên iOS.

## Quy trình thực hiện

Tách từng module theo feature, sử dụng adapter kết nối core hiện có.

Mỗi giai đoạn phải có implementation thực tế, unit test, widget test và regression test.

Chạy flutter analyze và flutter test trước khi commit.

Kiểm thử giao diện trên nhiều kích thước màn hình, cả iOS và Android nếu môi trường cho phép.

Cập nhật version, changelog, README và tài liệu kiến trúc.

Không merge vào nhánh ổn định khi chưa hoàn thành kiểm thử.

Ưu tiên hoàn thiện Design System và Photos trước, sau đó triển khai các tính năng thông minh. Không tạo hàng loạt màn hình placeholder chỉ để đánh dấu hoàn thành.

## **Định hướng sản phẩm cuối cùng**

Tôi muốn KCT Vault có ba lớp giá trị rõ ràng:

**Private Vault**

Lưu trữ và bảo vệ dữ liệu.

**Smart Photos**

Tổ chức và khám phá ký ức.

**Dot Mini**

Trợ lý cá nhân chạy local.

**Slogan đề xuất:** Your life. Your memories. Your AI.

**Phạm vi và giới hạn:** BRD này dựa trên source đã đọc qua GitHub, chưa phải kết quả kiểm thử giao diện thực tế trên iPhone. Prototype sử dụng dữ liệu minh họa. Thiết kế 5 tab, màu sắc, thuật toán ranking và roadmap là các quyết định tôi đề xuất. Chưa sửa hoặc commit source trong lượt này.
