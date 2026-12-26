# Giai đoạn 3 – Quản lý cập nhật Odysseus và đồng bộ với upstream

> **Trạng thái:** Chưa triển khai. Đây là giai đoạn tiếp theo sau khi Giai đoạn 2 hoàn tất.
> **Repository:** Tài liệu tiến độ của người dùng. Không chứa mã nguồn Odysseus và không phải bản fork.

## 1. Mục tiêu

Mở rộng chức năng **Check version** trong System Tray để người dùng có thể chủ động cập nhật mã nguồn Odysseus từ upstream sau khi xem thông tin phiên bản và xác nhận.

Luồng mong muốn:

1. Người dùng chọn **Check version** trong System Tray.
2. Odysseus kiểm tra commit local và commit mới nhất trên upstream branch dev.
3. Nếu local đã cập nhật, thông báo không có bản mới.
4. Nếu upstream có commit mới và repository có thể cập nhật an toàn, hiển thị thông tin commit và hỏi người dùng có muốn cập nhật hay không.
5. Chỉ thực hiện cập nhật sau khi người dùng xác nhận rõ ràng.
6. Nếu người dùng từ chối, đóng hộp thoại và giữ nguyên mã nguồn local.
7. Sau khi cập nhật thành công, thông báo kết quả và commit mới.

## 2. Phạm vi triển khai

- Tái sử dụng mục **Check version** hiện có trong System Tray.
- Bổ sung bước đánh giá trạng thái Git trước khi cập nhật.
- Bổ sung hộp thoại xác nhận cập nhật.
- Đồng bộ mã nguồn local với upstream bằng cơ chế an toàn.
- Thông báo rõ kết quả hoặc lý do không thể cập nhật.

Không thay đổi logic AI, model, provider hoặc cấu trúc vận hành của LM Studio.

## 3. Quy tắc Git an toàn

Trước khi triển khai phải xác định chính xác trạng thái repository local và upstream. Không được giả định tên remote hoặc tracking branch khi chưa kiểm tra.

Quy trình dự kiến:

- Xác nhận đúng repository C:\Users\ASUS\odysseus, đúng branch dev và đúng remote upstream.
- Fetch thông tin mới nhất từ remote trước khi quyết định có cập nhật.
- Kiểm tra git status, branch hiện tại, upstream tracking và quan hệ giữa local HEAD với upstream HEAD.
- Chỉ cho phép cập nhật theo kiểu **fast-forward only** khi local đang đứng sau upstream và không có commit local phân kỳ.
- Không dùng force push, force reset, hard reset, tự động stash, discard hoặc checkout cưỡng ép.
- Nếu có thay đổi tracked chưa commit, commit local phân kỳ, merge/rebase đang dở, conflict hoặc trạng thái Git không rõ ràng, dừng lại và thông báo; không tự sửa repository.
- Có thể tồn tại file untracked do người dùng chủ động tạo, ví dụ Odysseus.vbs. Không được xóa hoặc ghi đè file này. Phải kiểm tra trường hợp file untracked trùng đường dẫn với nội dung upstream trước khi cho phép cập nhật.
- Nếu thao tác cập nhật thất bại, báo lỗi cụ thể và không tự ý thực hiện biện pháp khôi phục có nguy cơ làm mất dữ liệu.
- Không tự khởi động lại Odysseus sau cập nhật trừ khi có thiết kế và xác nhận riêng.

## 4. Nguyên tắc giao diện và xác nhận

- Dùng hộp thoại xác nhận Windows phù hợp với launcher hiện tại.
- Nội dung cần cho biết local commit, upstream commit và số lượng commit đang chờ cập nhật nếu xác định được.
- Nút xác nhận phải thể hiện rõ hành động cập nhật; Cancel/No không thay đổi mã nguồn.
- Không gộp thao tác kiểm tra và cập nhật thành hành động tự động không có xác nhận.
- Nếu repository không ở trạng thái an toàn, chỉ hiển thị lý do và không đưa ra lựa chọn cập nhật có thể gây rủi ro.

## 5. Trình tự triển khai

1. Đọc lại phiên bản mới nhất của launch-windows.ps1, windows-tray.psm1 và các phần liên quan đến Check version.
2. Xác minh cách launcher hiện lấy local commit và upstream commit; kiểm tra remote/branch thực tế, không đoán cấu hình.
3. Thiết kế hàm kiểm tra Git working tree và phân loại các trạng thái: up-to-date, fast-forward, diverged, dirty và unsafe untracked.
4. Thiết kế hộp thoại hỏi xác nhận sau khi có kết quả kiểm tra an toàn.
5. Thực hiện cập nhật bằng fast-forward only; tuyệt đối không force.
6. Kiểm tra PowerShell Parser và mô phỏng các kết quả Git an toàn/không an toàn mà không ghi đè dữ liệu người dùng.
7. Chỉ thử cập nhật thật khi có commit upstream mới và người dùng xác nhận.

## 6. Điều kiện hoàn thành

- Check version phân biệt chính xác trạng thái đã cập nhật và có commit mới.
- Khi có bản mới, người dùng được xem thông tin và phải xác nhận trước khi cập nhật.
- Từ chối cập nhật không làm thay đổi repository.
- Chỉ fast-forward khi repository sạch và trạng thái Git an toàn.
- Các trạng thái không an toàn được phát hiện và dừng lại, không tự sửa.
- Không mất hoặc ghi đè file người dùng, đặc biệt là Odysseus.vbs.
- Không ảnh hưởng LM Studio.
- Có kiểm tra cú pháp và kiểm thử thực tế phù hợp trước khi chốt giai đoạn.

## 7. Nguyên tắc không thay đổi

- Không tự động cập nhật khi chỉ kiểm tra phiên bản.
- Không force, reset hard, discard hoặc tự động stash.
- Không tự giải quyết conflict.
- Không tự khởi động lại server sau cập nhật.
- Không dừng hoặc can thiệp LM Studio.


## 8. Đánh giá dài hạn: ChromaDB standalone trên Windows

### 8.1. Bối cảnh

Trong quá trình chuẩn bị cập nhật Odysseus từ upstream, phát hiện phiên bản upstream mới đã thay đổi cách giao tiếp với ChromaDB:

- Ứng dụng chuyển sang HTTP API v2 thông qua `httpx` và module `src/chroma_http.py`.
- Không còn sử dụng Python SDK `chromadb-client` trong môi trường `venv` của Odysseus.
- ChromaDB vẫn là một dịch vụ riêng; việc bỏ SDK khỏi `venv` không đồng nghĩa ứng dụng không còn cần ChromaDB server.
- Launcher Windows upstream hiện chưa có quy trình quản lý ChromaDB standalone tương đương phần hướng dẫn dành cho macOS.

Tại thời điểm kiểm tra trên máy người dùng, thư mục `data/chroma` tồn tại nhưng không thấy nội dung bên trong; các thiết lập `CHROMADB_HOST` và `CHROMADB_PORT` trong `.env` chỉ đang ở dạng comment. Cần xác minh lại trước khi triển khai hoặc khởi tạo dữ liệu.

### 8.2. Rủi ro đã cân nhắc

Không nên tự xây dựng một hệ thống ChromaDB Windows quá tùy biến vì có thể phát sinh:

- Không tương thích với thay đổi API, dependency hoặc cách khởi động của các bản Odysseus mới.
- Phải sửa launcher và process manager sau mỗi lần upstream thay đổi.
- Khó kiểm soát phiên bản ChromaDB và các thay đổi schema/migration dữ liệu.
- Tăng độ phức tạp khi chẩn đoán lỗi, cập nhật hoặc khôi phục.
- Rủi ro ảnh hưởng đến các thành phần Stage 2 vốn đã được kiểm thử ổn định.

### 8.3. Quyết định kiến trúc tạm thời

Ưu tiên phương án **ChromaDB standalone tách biệt với môi trường Python của Odysseus**, với các nguyên tắc:

1. Chỉ sử dụng phương thức cài đặt/CLI chính thức và có thể kiểm chứng trên Windows; chưa tự viết giải pháp thay thế khi chưa xác minh khả năng hỗ trợ.
2. Không cài `chromadb`, `chromadb-client` hoặc dependency của ChromaDB vào `venv` ứng dụng nếu upstream không yêu cầu.
3. ChromaDB chạy như một dịch vụ độc lập, giao tiếp qua HTTP API mà Odysseus hỗ trợ.
4. Khóa phiên bản ChromaDB đã kiểm thử; không tự động lấy phiên bản mới nhất mỗi lần khởi động.
5. Dữ liệu ChromaDB nằm ở vị trí riêng, có quy trình sao lưu trước khi nâng cấp hoặc migration.
6. Nếu cần tích hợp launcher, chỉ bổ sung lớp khởi chạy/kiểm tra/dừng dịch vụ mỏng. Tránh sửa sâu `launch-windows.ps1` và tránh làm phức tạp `windows-process.psm1`.
7. Không để launcher quản lý hoặc tác động đến LM Studio.
8. Nếu upstream bổ sung hỗ trợ Windows chính thức trong tương lai, ưu tiên chuyển sang cách upstream hỗ trợ và loại bỏ phần tùy chỉnh không còn cần thiết.

Đây là quyết định kiến trúc định hướng, **chưa phải quyết định triển khai đã được xác nhận**.

### 8.4. Kế hoạch kiểm chứng trước khi tích hợp

**Bước A – Kiểm chứng độc lập, chưa sửa repo Odysseus:**

- Xác minh nguồn phát hành và cách cài ChromaDB CLI/standalone chính thức trên Windows.
- Xác minh khả năng ghim phiên bản và nâng cấp có kiểm soát.
- Chạy thử dịch vụ riêng trên localhost, kiểm tra HTTP API v2 và khả năng lưu dữ liệu vào thư mục chỉ định.
- Kiểm tra cách dừng dịch vụ và khởi động lại sau khi Windows khởi động lại.
- Xác minh rõ vị trí dữ liệu và khả năng sao lưu/khôi phục.

**Bước B – Đánh giá tương thích:**

- Đối chiếu phiên bản ChromaDB thử nghiệm với HTTP API v2 mà phiên bản Odysseus hiện tại sử dụng.
- Kiểm tra các luồng RAG/semantic memory có hoạt động hay không.
- Kiểm tra trường hợp ChromaDB không khả dụng: ứng dụng có khởi động và fallback đúng như thiết kế upstream hay không.

**Bước C – Chỉ tích hợp khi thử nghiệm đạt:**

- Thiết kế vòng đời dịch vụ độc lập, không dùng chung process group với LM Studio hoặc các tiến trình không thuộc Odysseus.
- Đảm bảo thứ tự shutdown an toàn và không làm hỏng dữ liệu.
- Kiểm thử riêng các trường hợp lỗi trước khi đưa vào launcher chính.

### 8.5. Điều kiện dừng

Không triển khai tích hợp nếu:

- Không có phương thức cài đặt Windows đáng tin cậy, có thể ghim phiên bản.
- Phải duy trì một bộ mã tùy biến lớn hoặc sửa sâu mã nguồn upstream.
- Không thể xác minh tương thích HTTP API v2.
- Không có phương án sao lưu/khôi phục dữ liệu rõ ràng.
- Việc quản lý tiến trình có nguy cơ tác động đến LM Studio hoặc làm mất ổn định Stage 2.

Trong trường hợp đó, tạm thời giữ cơ chế fallback của Odysseus khi ChromaDB không khả dụng, thay vì cố hoàn thiện một giải pháp native Windows thiếu bền vững.

### 8.6. Trạng thái

- [x] Đã nhận diện ChromaDB là dịch vụ riêng, không chỉ là Python dependency.
- [x] Đã thống nhất ưu tiên tách biệt ChromaDB khỏi `venv` Odysseus.
- [x] Đã thống nhất không tự động nâng phiên bản ChromaDB cùng mỗi lần cập nhật Odysseus.
- [x] Đã thống nhất chỉ tích hợp lớp quản lý dịch vụ tối thiểu nếu kiểm chứng thành công.
- [ ] Chưa xác minh hoàn chỉnh quy trình cài đặt, khóa phiên bản và vận hành ChromaDB standalone trên Windows.
- [ ] Chưa chỉnh sửa launcher hoặc process manager cho ChromaDB.
- [ ] Chưa chạy kiểm thử tích hợp với Odysseus.

**Kết luận:** Tính tương thích dài hạn và khả năng bảo trì được ưu tiên hơn việc hoàn thành tích hợp nhanh. Chỉ triển khai sau khi chứng minh được giải pháp Windows ổn định, độc lập và dễ thay thế.
