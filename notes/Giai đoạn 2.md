# Giai đoạn 2 – Triển khai System Tray và quản lý trạng thái Odysseus trên Windows

> **Trạng thái cập nhật 26/12/2026:** Giai đoạn 2 đã hoàn thành theo các bài kiểm thử tích hợp do người dùng thực hiện. Tính năng hỏi xác nhận và cập nhật/merge từ upstream được chuyển thành hạng mục triển khai tiếp theo, không còn để dành cho một giai đoạn xa hơn.
> **Repository:** Tài liệu tiến độ của người dùng. Không chứa mã nguồn Odysseus và không phải bản fork.

## 1. Mục tiêu

Triển khai lớp quản lý Windows cho Odysseus, sử dụng PowerShell và Windows Forms để:

- Hiển thị biểu tượng Odysseus trong System Tray.
- Quản lý vòng đời server bằng tiến trình được launcher khởi chạy.
- Theo dõi tình trạng ứng dụng thông qua endpoint health nhẹ.
- Cho phép mở giao diện, kiểm tra phiên bản thủ công và thoát ứng dụng an toàn.
- Giữ mức sử dụng tài nguyên nền thấp, không tạo monitor process riêng nếu không cần thiết.

Giai đoạn này chỉ thay đổi lớp launcher Windows và các module liên quan; không can thiệp logic AI, model hoặc provider của Odysseus.

## 2. Các thành phần đã triển khai

### 2.1. `scripts/windows-tray.psm1`

Đã tạo module System Tray bằng Windows Forms `NotifyIcon`.

Các chức năng hiện có:

- `New-OdysseusTray`: tạo biểu tượng và menu Tray.
- `Set-OdysseusTrayStatus`: cập nhật trạng thái hiển thị.
- `Start-OdysseusTrayLoop`: chạy message loop và timer.
- `Stop-OdysseusTray`: dừng timer và giải phóng tài nguyên Tray.

Menu hiện tại có:

- Status (mục trạng thái không cho chỉnh sửa, đặt ở đầu menu).
- Open.
- Check version.
- Exit.

Module yêu cầu PowerShell chạy ở chế độ STA, phù hợp với Windows Forms.

### 2.2. `scripts/windows-process.psm1`

Đã tạo module quản lý tiến trình Windows với hai chức năng:

- `Start-OdysseusServer`: khởi chạy `src.app_cli` bằng Python trong virtual environment.
- `Stop-OdysseusServer`: gửi `CTRL_BREAK_EVENT` tới process group và chờ tiến trình kết thúc.

Cơ chế này được chọn sau khi xác minh Uvicorn trong `src.app_cli` đã xử lý `SIGBREAK`. Không sử dụng lệnh kill toàn bộ tiến trình Python và không can thiệp LM Studio.

**Kết quả kiểm thử thực tế:** Server khởi chạy, phản hồi `/api/health`, nhận `CTRL_BREAK_EVENT`, hoàn tất graceful shutdown; tiến trình thuộc phiên chạy kết thúc và cổng `127.0.0.1:7000` được giải phóng.

## 3. Tích hợp vào `launch-windows.ps1`

Launcher điều phối:

- Nạp hai module quản lý tiến trình và System Tray.
- Khởi chạy server qua `Start-OdysseusServer`.
- Tạo System Tray và cung cấp callback cho Open, Check version và Exit.
- Theo dõi sức khỏe qua `/api/health`.
- Kiểm tra phiên bản bằng cách đối chiếu `source_commit` local với upstream branch `dev`.

Các thay đổi hoàn thiện trong quá trình rà soát cuối:

1. Khối `finally` xác minh server đã dừng trước khi giải phóng Tray; nếu server vẫn chạy, launcher giữ khả năng quản lý và thử Exit lại.
2. Callback `$onExit` chỉ đánh dấu `TrayDisposed` sau khi thao tác giải phóng Tray hoàn tất.
3. `$onTick` kiểm tra `$serverProcess.HasExited` trước khi gọi HTTP health endpoint.
4. Khi phát hiện server đã thoát, launcher chuyển Tray sang Error, ghi cảnh báo một lần và dừng timer health check. Tray vẫn tồn tại để người dùng chọn Exit; không tiếp tục polling định kỳ.
5. Không thêm cơ chế tự khởi động lại server.

## 4. Kết quả kiểm thử tích hợp cuối cùng

Người dùng đã chạy các bước kiểm thử tích hợp sau khi hoàn tất chỉnh sửa và xác nhận không có lỗi:

| Hạng mục | Kết quả |
|---|---|
| Khởi chạy bằng `Odysseus.vbs` | Đạt |
| System Tray xuất hiện và hiển thị Running | Đạt |
| Menu Open mở giao diện Odysseus | Đạt |
| Menu Check version | Đã xác nhận hoạt động ở các lượt kiểm thử trước |
| Menu Exit | Đạt |
| Graceful shutdown | Đạt |
| Tiến trình Odysseus kết thúc | Đạt trong lượt kiểm thử trước |
| Cổng `127.0.0.1:7000` được giải phóng | Đạt trong lượt kiểm thử trước |
| LM Studio vẫn hoạt động độc lập | Đạt |
| Ẩn cửa sổ PowerShell sau health check | Đã xác nhận hoạt động sau khi chọn Windows Console Host |

Các thay đổi cuối trong launcher đều đã qua PowerShell Parser với kết quả `Syntax check: PASSED`.

**Giới hạn xác minh:** Những nhánh bất thường như graceful shutdown thất bại, server tự thoát ngoài dự kiến hoặc lỗi Dispose của Tray chưa được cố tình kích hoạt trong runtime. Các nhánh này đã được rà soát và kiểm tra cú pháp; không xem đó là bằng chứng rằng mọi tình huống lỗi đều đã được kiểm thử thực tế.

## 5. Nguyên tắc tài nguyên và an toàn

- Health check sử dụng endpoint nội bộ `/api/health`, không gọi model hoặc AI.
- Kiểm tra phiên bản chỉ chạy khi người dùng chủ động yêu cầu.
- Không tạo tiến trình monitor độc lập.
- Không kết thúc tất cả tiến trình Python.
- Không dừng hoặc can thiệp LM Studio.
- Không thay đổi logic AI/provider.
- Không tự động khởi động lại server.
- Không tự ý reset, discard hoặc force checkout mã nguồn local.

## 6. Kết luận Giai đoạn 2

**Giai đoạn 2 được chốt hoàn thành** theo phạm vi triển khai System Tray, quản lý tiến trình, health monitoring, kiểm tra phiên bản thủ công và graceful shutdown. Người dùng đã xác nhận vòng kiểm thử tích hợp cuối không phát sinh lỗi.

Các ghi chú lịch sử ở những mục cũ từng ghi “chưa hoàn thành/chờ kiểm thử” phản ánh trạng thái tại thời điểm viết; kết quả ở Mục 4 và Mục 6 là trạng thái mới nhất, thay thế các nhận định cũ đó.

---

## 7. Tính năng tiếp theo: Check version → hỏi xác nhận → cập nhật/merge

Người dùng quyết định triển khai luôn tính năng mở rộng này sau khi chốt Giai đoạn 2.

### 7.1. Luồng sử dụng mong muốn

1. Người dùng chọn **Check version** trong System Tray.
2. Odysseus kiểm tra commit local và commit mới nhất trên upstream branch `dev`.
3. Nếu local đã cập nhật, thông báo không có bản mới.
4. Nếu upstream có commit mới và local có thể cập nhật an toàn, hiển thị thông tin commit và hỏi người dùng có muốn merge/cập nhật hay không.
5. Chỉ khi người dùng xác nhận rõ ràng mới thực hiện cập nhật.
6. Nếu người dùng từ chối, đóng hộp thoại và giữ nguyên mã nguồn local.
7. Sau khi cập nhật thành công, thông báo kết quả và commit mới.

### 7.2. Quy tắc Git an toàn

Trước khi triển khai phải xác định chính xác trạng thái repository local và upstream. Quy trình dự kiến:

- Xác nhận đúng repository `C:\Users\ASUS\odysseus`, đúng branch `dev` và đúng remote upstream.
- Fetch thông tin mới nhất từ remote trước khi quyết định có cập nhật.
- Kiểm tra `git status`, branch hiện tại, upstream tracking và quan hệ giữa local HEAD với `origin/dev`.
- Chỉ cho phép cập nhật theo kiểu **fast-forward only** khi local đang đứng sau upstream và không có commit local phân kỳ.
- Không dùng force push, force reset, hard reset, tự động stash, discard hoặc checkout cưỡng ép.
- Nếu có thay đổi tracked chưa commit, commit local phân kỳ, merge/rebase đang dở, conflict hoặc trạng thái Git không rõ ràng, dừng lại và thông báo; không tự sửa repository.
- Có thể tồn tại file untracked do người dùng chủ động tạo, ví dụ `Odysseus.vbs`. Không được xóa hoặc ghi đè file này. Cần kiểm tra an toàn đối với file untracked và trường hợp file trùng đường dẫn với nội dung upstream trước khi cho phép cập nhật.
- Nếu thao tác cập nhật thất bại, giữ nguyên dữ liệu; báo lỗi cụ thể và hướng dẫn xử lý thủ công.
- Không tự khởi động lại Odysseus sau cập nhật trừ khi có thiết kế và xác nhận riêng.

### 7.3. Nguyên tắc giao diện và xác nhận

- Dùng hộp thoại xác nhận Windows phù hợp với launcher hiện tại.
- Nội dung phải cho biết local commit, upstream commit và số lượng commit đang chờ cập nhật nếu xác định được.
- Nút xác nhận phải thể hiện rõ hành động cập nhật; Cancel/No không thay đổi mã nguồn.
- Không gộp thao tác kiểm tra và cập nhật thành hành động tự động không có xác nhận.
- Nếu repository không ở trạng thái an toàn, chỉ hiển thị lý do và không đưa ra lựa chọn cập nhật có thể gây rủi ro.

### 7.4. Trình tự triển khai

1. Đọc lại phiên bản mới nhất của `launch-windows.ps1`, `windows-tray.psm1` và các phần liên quan đến Check version.
2. Xác minh cách launcher hiện lấy local commit và upstream commit; không đoán cấu trúc remote hoặc branch.
3. Thiết kế hàm kiểm tra Git working tree và phân loại các trạng thái fast-forward, up-to-date, diverged, dirty và unsafe untracked.
4. Thiết kế hộp thoại hỏi xác nhận sau khi có kết quả kiểm tra an toàn.
5. Thực hiện cập nhật bằng fast-forward only; tuyệt đối không force.
6. Kiểm tra parser, mô phỏng các kết quả Git an toàn/không an toàn mà không ghi đè dữ liệu người dùng.
7. Chỉ sau đó mới thử cập nhật thật khi có commit upstream mới và người dùng xác nhận.

**Phạm vi hiện tại:** Đây là hạng mục triển khai kế tiếp được người dùng yêu cầu thực hiện ngay sau khi chốt Giai đoạn 2. Không còn trì hoãn tính năng này sang một giai đoạn xa hơn.
