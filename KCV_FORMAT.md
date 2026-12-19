# KCV Binary V1 · Hồ sơ thử nghiệm một đối tượng

Đường dẫn objects/xx/id.kcv với id là 16 byte ngẫu nhiên biểu diễn bằng 32 ký tự hex thường, xx là hai ký tự đầu. Hex chỉ dùng cho định danh. Blob lưu byte nhị phân. ID phải đi cùng blob khi di chuyển.

| Offset | Byte | Giá trị |
|---|---:|---|
| 0 | 4 | ASCII KCV! |
| 4 | 1 | 1 phiên bản |
| 5 | 1 | 1 AES-256-GCM |
| 6 | 1 | 0 không nén |
| 7 | 1 | 1 nội dung nguyên file |
| 8 | 4 | 0 dự phòng |
| 12 | 4 | N unsigned big endian, 1…8388608 |
| 16 | 12 | nonce CSPRNG mới mỗi lần |
| 28 | N | ciphertext |
| 28+N | 16 | tag đầy đủ |

Recovery Key là 32 byte ngẫu nhiên, nhập xuất Base64URL có padding. Không dùng mật khẩu. HKDF-SHA256 theo RFC 5869, đầu ra 32 byte cho từng bước, salt là 16 byte ID thô. IKM bước đầu là Recovery Key, info UTF-8 kcv/v1/master. IKM bước sau là master của đối tượng, info kcv/v1/content. Dành riêng metadata, thumbnail và dedup thay cho content trong các hồ sơ tương lai. Không dùng lại cặp khóa và nonce.

AAD = header 16 byte nối ID thô. Kiểm tra kích thước và toàn bộ trường cố định trước khi giải mã. Từ chối byte dư, version lạ, ID sai hoặc tag sai. Không xuất plaintext trước khi xác thực. SHA-256 dùng đối chiếu cục bộ. Base64 của API Contents chỉ là lớp vận chuyển. Kích thước, thời điểm commit và tác giả Git vẫn có thể quan sát được.

Vector độc lập trong test/vector.cjs dùng Node crypto. Chạy node test/vector.cjs để tái tạo fixture. Giá trị cố định chỉ dành cho test. Hồ sơ này chưa quy định vault đa đối tượng, chunk hay catalog. Phải cấp loại mới và đặc tả AAD trước khi hỗ trợ chúng.

## Profil sao lưu tự động 0.3

Mỗi kho mới dùng một Recovery Key ngẫu nhiên riêng. Mọi blob vẫn dùng bộ mã hóa V1 với salt là ID 16 byte. Ngoại lệ về quy tắc đặt tên trong chế độ tự động được liệt kê dưới đây.

- .kcv/root.kcv có ID 16 byte zero. Plaintext UTF-8 là chuỗi «KCT Vault 1/» nối ID repo GitHub dạng thập phân. Khi đổi tên kho, chọn lại kho có cùng ID. Không khởi tạo lại nếu xác thực thất bại.
- Khóa nhận diện D = HMAC-SHA256(Recovery Key thô, UTF8("kcv/v1/dedup")). ID(label) là 16 byte đầu của HMAC-SHA256(D, UTF8(label)). Ký hiệu H(x) bên dưới là SHA-256 dạng hex thường.
- Mỗi tài nguyên chia tuần tự thành khối tối đa 8 MiB. ID khối dùng label "chunk/" nối H(plaintext). Đường dẫn như V1. Mỗi lần mã hóa vẫn tạo nonce mới. Đối tượng đã có phải giải mã và so hash trước khi tái sử dụng.
- .kcv/catalog/xx/id.kcv là một bản ghi độc lập kiêm manifest. ID dùng label "manifest/" nối H(JSON UTF-8 nguyên byte). JSON chứa v, created (UTC), type và files. Mỗi phần tử files chứa name, size và parts là danh sách ID khối theo thứ tự. Live Photo có ảnh trước, video sau. Khi khôi phục phải xác thực bản ghi, kiểm tra ID, lần lượt xác thực từng khối, kiểm tra tổng độ dài và chỉ xuất khi đầy đủ. Không dùng trực tiếp tên từ manifest làm đường dẫn.
- Các lần đọc lại sau PUT kiểm tra toàn vẹn tại thời điểm sao lưu. Dấu hoàn tất trên máy không phát hiện các lần xóa hoặc thay đổi phía GitHub về sau. Không xóa bản gốc.

## 0.4 · Thư viện từ xa

Danh mục lấy từ các blob thường trong cây Git của HEAD theo mẫu .kcv/catalog/xx/id.kcv. Từ chối cây bị cắt ngắn khi đối chiếu trước khi xóa. So sánh mã blob Git giúp phát hiện thay đổi sau thời điểm quét. AES-GCM và SHA-256 vẫn chịu trách nhiệm xác minh bản gốc.

Ảnh thu nhỏ tùy chọn của bản ghi id dùng đường dẫn .kcv/previews/xx/id.kcv, xx là hai ký tự đầu của id. Salt của blob là ID("preview/" nối id) theo hàm HMAC ở trên. Nội dung sau giải mã là JPEG. Bản ghi không có ảnh thu nhỏ vẫn hợp lệ.

## KCVK v1 (.kcvkey)

89 bytes in order. Header (ASCII KCVK, byte 0x01, 16 random salt bytes), 12 random nonce bytes, 40 ciphertext bytes, 16 authentication tag bytes. Derive 32 bytes with PBKDF2-HMAC-SHA256, 600000 iterations, password encoded as UTF-8 without normalization, using the header salt. AES-256-GCM authenticates the complete 21-byte header as AAD. Plaintext contains a positive GitHub repository ID (signed int64 big-endian) followed by the raw 32-byte vault key. Validate the tag, repository ID and encrypted vault root before accepting the key. No GitHub credentials are stored in this file.

## Bản ghi nhãn và album v1

Mỗi thay đổi tạo một đối tượng bất biến tại `.kcv/records/xx/<id>.kcv`. ID ngẫu nhiên 128 bit, xx là hai ký tự hex đầu. ID dùng cho HKDF và AAD là `fingerprint(key, "metadata/v1/<id>")` thay vì ID thô trên đường dẫn. Tách miền này khỏi ảnh gốc và thumbnail. Giữ nguyên thuật toán AES-256-GCM của KCV Binary V1. JSON UTF-8 được đệm khoảng trắng đến bội số 1.024 byte trước khi mã hóa. Kích thước xấp xỉ, loại đối tượng, số lượng tệp, thời điểm và tác giả commit vẫn có thể quan sát được trên GitHub.

Bản ghi chứa v, at (microsecond), asset (mã manifest hoặc mã quy tắc) và kind. Dạng ai chứa model, state, scores chỉ theo taxonomy. Dạng edit chứa tag và yes, giá trị false ghi lại việc từ chối. Dạng rule chứa title, filter, deleted và tùy chọn hidden, exclude. Chỉ lưu bộ lọc khi người dùng chọn lưu quy tắc. Không có trường ảnh cắt khuôn mặt, embedding, lịch sử tìm kiếm hay tên nhóm người. Đọc lại theo at rồi mã bản ghi để phá hòa. Chỉnh sửa thủ công ưu tiên hơn phân loại, hai chỉnh sửa cùng nhãn phụ thuộc đồng hồ thiết bị. Xóa quy tắc không xóa các commit trước đó.

Tầng GitHub chỉ nhận SealedUpload do thư viện KCV tạo, dùng tên commit cố định và danh sách đường dẫn được phép. Trước mỗi PUT kiểm tra lại kho private, quyền ghi và định danh. Người có quyền quản trị vẫn có thể thay đổi trạng thái kho sau khi kiểm tra. Không dùng kho mã nguồn công khai làm kho ảnh.

## Video dung lượng lớn · 0.8.3

Giữ định dạng V1. Một video có một manifest loại video, một phần tử files và tối đa một ảnh đại diện gắn theo ID manifest. Bộ đếm dựa vào catalog. Các đối tượng trong objects không tạo mục thư viện. Không chia theo thời lượng, cắt khung hình hay chuyển mã.

- Với L byte gốc, số khối là 1 + (L − 1) div 8.388.608. Mỗi khối đủ 8 MiB ngoại trừ khối cuối có thể ngắn hơn. Đối tượng mã hóa lớn nhất là 8.388.652 byte, dưới 500.000.000 byte.
- Danh sách parts trong manifest mã hóa là nguồn xác định thứ tự duy nhất. Một ID có thể xuất hiện nhiều lần nếu nội dung lặp. Không sắp xếp lại hoặc loại trùng khi ghép.
- Mỗi ID trong mảng JSON cần 35 byte tính cả dấu phân cách. Chừa 64 KiB cho phần metadata và ảnh ghép Live Photo. V1 cho phép tối đa (8.388.608 − 65.536) div 35 khối video. Dung lượng thiết bị và giới hạn dịch vụ có thể thấp hơn.
- Kiểm tra số khối, ID, xác thực từng khối và độ dài, ghi tuần tự vào tệp tạm cùng thư mục rồi đổi tên khi hoàn tất. Thiếu hoặc sai một khối thì dừng. Bản gốc trên máy không bị xóa bởi thao tác ghép.

### Thử ghép MOV trên máy

Chạy từ thư mục gốc với Flutter, FFmpeg, Python 3 và cmp. Tệp MOV thử dài hai giây, dùng atom free hợp lệ để vượt 1 GiB. Kho trong bài thử giữ các khối KCV trên máy, không kết nối GitHub. Bài thử đối chiếu toàn bộ byte bằng cmp và giải mã video bằng FFmpeg.

```sh
fixture=$(mktemp -d)
ffmpeg -loglevel error -f lavfi -i testsrc2=s=320x240:r=24 -t 2 -c:v libx264 -pix_fmt yuv420p "$fixture/source.mov"
python3 - "$fixture/source.mov" <<'PY'
import struct,sys
with open(sys.argv[1],'ab') as file:
    size=1073741825
    file.write(struct.pack('>I4s',size-file.tell(),b'free'))
    file.truncate(size)
PY
flutter test --dart-define=KCV_VIDEO_FIXTURE="$fixture" tool/video_roundtrip_test.dart
```

Dọn thư mục thử sau khi đối chiếu. Dự trù ít nhất 1,1 GB dung lượng trống để ghép tệp.
