# Đánh giá ChromaDB standalone trên Windows

> **Trạng thái cập nhật 26/12/2026:** Mới là định hướng và kế hoạch kiểm chứng. Chưa cài đặt, tích hợp launcher hoặc kiểm thử với Odysseus trên Windows.
> **Phạm vi:** Tài liệu nghiên cứu riêng; không chứa mã nguồn Odysseus và không phải bản fork.

## 1. Bối cảnh

Trong quá trình chuẩn bị cập nhật Odysseus từ upstream, phát hiện phiên bản upstream mới đã thay đổi cách giao tiếp với ChromaDB:

- Ứng dụng chuyển sang HTTP API v2 thông qua `httpx` và module `src/chroma_http.py`.
- Không còn sử dụng Python SDK `chromadb-client` trong môi trường `venv` của Odysseus.
- ChromaDB vẫn là một dịch vụ riêng; việc bỏ SDK khỏi `venv` không đồng nghĩa ứng dụng không còn cần ChromaDB server.
- Launcher Windows upstream hiện chưa có quy trình quản lý ChromaDB standalone tương đương phần hướng dẫn dành cho macOS.

Tại thời điểm kiểm tra trên máy người dùng, thư mục `data/chroma` tồn tại nhưng không thấy nội dung bên trong; các thiết lập `CHROMADB_HOST` và `CHROMADB_PORT` trong `.env` chỉ đang ở dạng comment. Cần xác minh lại trước khi triển khai hoặc khởi tạo dữ liệu.

## 2. Rủi ro dài hạn

Không nên tự xây dựng một hệ thống ChromaDB Windows quá tùy biến vì có thể phát sinh:

- Không tương thích với thay đổi API, dependency hoặc cách khởi động của các bản Odysseus mới.
- Phải sửa launcher và process manager sau mỗi lần upstream thay đổi.
- Khó kiểm soát phiên bản ChromaDB và các thay đổi schema/migration dữ liệu.
- Tăng độ phức tạp khi chẩn đoán lỗi, cập nhật hoặc khôi phục.
- Rủi ro ảnh hưởng đến các thành phần Stage 2 vốn đã được kiểm thử ổn định.

## 3. Định hướng kiến trúc tạm thời

Ưu tiên phương án **ChromaDB standalone tách biệt với môi trường Python của Odysseus**, với các nguyên tắc:

1. Chỉ sử dụng phương thức cài đặt/CLI chính thức và có thể kiểm chứng trên Windows; chưa tự viết giải pháp thay thế khi chưa xác minh khả năng hỗ trợ.
2. Không cài `chromadb`, `chromadb-client` hoặc dependency của ChromaDB vào `venv` ứng dụng nếu upstream không yêu cầu.
3. ChromaDB chạy như một dịch vụ độc lập, giao tiếp qua HTTP API mà Odysseus hỗ trợ.
4. Khóa phiên bản ChromaDB đã kiểm thử; không tự động lấy phiên bản mới nhất mỗi lần khởi động.
5. Dữ liệu ChromaDB nằm ở vị trí riêng, có quy trình sao lưu trước khi nâng cấp hoặc migration.
6. Nếu cần tích hợp launcher, chỉ bổ sung lớp khởi chạy/kiểm tra/dừng dịch vụ mỏng. Tránh sửa sâu `launch-windows.ps1` và tránh làm phức tạp `windows-process.psm1`.
7. Không để launcher quản lý hoặc tác động đến LM Studio.
8. Nếu upstream bổ sung hỗ trợ Windows chính thức trong tương lai, ưu tiên chuyển sang cách upstream hỗ trợ và loại bỏ phần tùy chỉnh không còn cần thiết.

Đây là định hướng để thảo luận, **chưa phải quyết định triển khai đã được xác nhận**.

## 4. Kế hoạch kiểm chứng trước khi tích hợp

### Bước A – Kiểm chứng độc lập, chưa sửa repo Odysseus

- Xác minh nguồn phát hành và cách cài ChromaDB CLI/standalone chính thức trên Windows.
- Xác minh khả năng ghim phiên bản và nâng cấp có kiểm soát.
- Chạy thử dịch vụ riêng trên localhost, kiểm tra HTTP API v2 và khả năng lưu dữ liệu vào thư mục chỉ định.
- Kiểm tra cách dừng dịch vụ và khởi động lại sau khi Windows khởi động lại.
- Xác minh rõ vị trí dữ liệu và khả năng sao lưu/khôi phục.

### Bước B – Đánh giá tương thích

- Đối chiếu phiên bản ChromaDB thử nghiệm với HTTP API v2 mà phiên bản Odysseus hiện tại sử dụng.
- Kiểm tra các luồng RAG/semantic memory có hoạt động hay không.
- Kiểm tra trường hợp ChromaDB không khả dụng: ứng dụng có khởi động và fallback đúng như thiết kế upstream hay không.

### Bước C – Chỉ tích hợp khi thử nghiệm đạt

- Thiết kế vòng đời dịch vụ độc lập, không dùng chung process group với LM Studio hoặc các tiến trình không thuộc Odysseus.
- Đảm bảo thứ tự shutdown an toàn và không làm hỏng dữ liệu.
- Kiểm thử riêng các trường hợp lỗi trước khi đưa vào launcher chính.

## 5. Điều kiện dừng

Không triển khai tích hợp nếu:

- Không có phương thức cài đặt Windows đáng tin cậy, có thể ghim phiên bản.
- Phải duy trì một bộ mã tùy biến lớn hoặc sửa sâu mã nguồn upstream.
- Không thể xác minh tương thích HTTP API v2.
- Không có phương án sao lưu/khôi phục dữ liệu rõ ràng.
- Việc quản lý tiến trình có nguy cơ tác động đến LM Studio hoặc làm mất ổn định Stage 2.

Trong trường hợp đó, tạm thời giữ cơ chế fallback của Odysseus khi ChromaDB không khả dụng, thay vì cố hoàn thiện một giải pháp native Windows thiếu bền vững.

## 6. Trạng thái

- [x] Đã nhận diện ChromaDB là dịch vụ riêng, không chỉ là Python dependency.
- [x] Đã thống nhất ưu tiên tách biệt ChromaDB khỏi `venv` Odysseus.
- [x] Đã thống nhất không tự động nâng phiên bản ChromaDB cùng mỗi lần cập nhật Odysseus.
- [x] Đã thống nhất chỉ tích hợp lớp quản lý dịch vụ tối thiểu nếu kiểm chứng thành công.
- [ ] Chưa xác minh hoàn chỉnh quy trình cài đặt, khóa phiên bản và vận hành ChromaDB standalone trên Windows.
- [ ] Chưa chỉnh sửa launcher hoặc process manager cho ChromaDB.
- [ ] Chưa chạy kiểm thử tích hợp với Odysseus.

**Kết luận:** Tính tương thích dài hạn và khả năng bảo trì được ưu tiên hơn việc hoàn thành tích hợp nhanh. Chỉ triển khai sau khi chứng minh được giải pháp Windows ổn định, độc lập và dễ thay thế.
