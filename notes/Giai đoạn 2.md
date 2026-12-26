# Giai đoạn 2 – Triển khai System Tray và quản lý trạng thái Odysseus trên Windows

> **Trạng thái cập nhật 26/12/2026:** Giai đoạn 2 đã hoàn thành theo các bài kiểm thử tích hợp do người dùng thực hiện. Hạng mục hỏi xác nhận và cập nhật/đồng bộ mã nguồn từ upstream được tách thành Giai đoạn 3.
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

## 7. Chuyển tiếp sang Giai đoạn 3

Giai đoạn 2 đã hoàn tất. Hạng mục mở rộng **Check version → hỏi xác nhận → cập nhật/đồng bộ với upstream** được quản lý riêng trong tài liệu [Giai đoạn 3](Giai%20%C4%91o%E1%BA%A1n%203.md).

Giai đoạn 3 sẽ tập trung vào quy trình cập nhật Git an toàn, chỉ thực hiện sau khi người dùng xác nhận và không ghi đè dữ liệu local.