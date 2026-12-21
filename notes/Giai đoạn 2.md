# Giai đoạn 2 – Triển khai System Tray và quản lý trạng thái Odysseus trên Windows

> **Trạng thái:** Đang triển khai – các module nền tảng đã được tạo và kiểm thử riêng; tích hợp toàn bộ launcher chưa được xác nhận bằng một lượt chạy thực tế.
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

- Open Odysseus.
- Status (mục trạng thái không cho chỉnh sửa).
- Check version.
- Exit Odysseus.

Module yêu cầu PowerShell chạy ở chế độ STA, phù hợp với Windows Forms.

**Kết quả kiểm thử riêng:** Import module, tạo NotifyIcon, cập nhật trạng thái Running, giữ biểu tượng trong thời gian ngắn và giải phóng tài nguyên đã hoàn tất mà không phát sinh lỗi. Đây là kiểm thử module độc lập; chưa chứng minh launcher tích hợp đã hoạt động hoàn chỉnh.

### 2.2. `scripts/windows-process.psm1`

Đã tạo module quản lý tiến trình Windows với hai chức năng:

- `Start-OdysseusServer`: khởi chạy `src.app_cli` bằng Python trong virtual environment.
- `Stop-OdysseusServer`: gửi `CTRL_BREAK_EVENT` tới process group và chờ tiến trình kết thúc.

Cơ chế này được chọn sau khi xác minh Uvicorn trong `src.app_cli` đã xử lý `SIGBREAK`. Không sử dụng lệnh kill toàn bộ tiến trình Python và không can thiệp LM Studio.

**Kết quả kiểm thử thực tế:**

1. Khởi chạy Odysseus bằng module và nhận được PID của tiến trình được launcher tạo.
2. Xác nhận server phản hồi tại `/api/health` với trạng thái `healthy`.
3. Gửi `CTRL_BREAK_EVENT` thông qua `Stop-OdysseusServer`.
4. Log xác nhận Uvicorn bắt đầu shutdown, scheduler dừng và các MCP server con ngắt kết nối.
5. Tiến trình launcher chờ đã kết thúc; kiểm tra sau đó không còn các tiến trình thuộc phiên chạy đã thử.
6. Cổng `127.0.0.1:7000` không còn lắng nghe sau khi dừng.

Kết quả trên xác nhận cơ chế graceful shutdown đã hoạt động trong lượt kiểm thử này. Chưa nên xem đây là bằng chứng cho mọi tình huống lỗi hoặc mọi cấu hình tiến trình.

## 3. Tích hợp vào `launch-windows.ps1`

Phần cuối launcher đã được thay đổi để:

- Nạp `windows-process.psm1` và `windows-tray.psm1`.
- Khởi chạy server qua `Start-OdysseusServer`.
- Tạo System Tray và cung cấp callback cho kiểm tra phiên bản, thoát ứng dụng.
- Thiết lập health monitoring thông qua `/api/health`.
- Dự kiến so sánh `source_commit` từ `/api/version` với commit mới nhất của repository upstream `odysseus-dev/odysseus`, nhánh `dev`, khi người dùng chủ động chọn Check version.

**Kiểm tra hiện tại:** PowerShell Parser báo `Syntax check: PASSED` cho file `launch-windows.ps1`.

Tuy nhiên, kiểm tra cú pháp chỉ xác nhận cấu trúc PowerShell hợp lệ. Nó không xác nhận callback, timer, health recovery, ẩn cửa sổ console hoặc toàn bộ vòng đời Tray hoạt động đúng khi chạy thực tế.

## 4. Những nội dung đã xác minh và chưa xác minh

| Hạng mục | Kết quả hiện tại |
|---|---|
| Import và chạy thử module Tray riêng | Đã kiểm thử |
| Tạo và cập nhật NotifyIcon trong lượt thử riêng | Đã kiểm thử |
| Khởi chạy server qua process module | Đã kiểm thử |
| Gửi tín hiệu graceful shutdown | Đã kiểm thử thành công |
| Xác nhận tiến trình và cổng server kết thúc trong lượt thử | Đã kiểm thử |
| Cú pháp launcher sau tích hợp | Đã kiểm tra, PASSED |
| Khởi chạy toàn bộ launcher và thấy Tray tồn tại xuyên suốt | Chưa kiểm thử |
| Health monitoring khi khởi động, lỗi và phục hồi | Chưa kiểm thử tích hợp |
| Ẩn PowerShell sau khi health check thành công | Chưa xác minh |
| Check version qua GitHub | Chưa kiểm thử |
| Đo CPU/RAM khi launcher ở trạng thái nhàn rỗi | Chưa thực hiện |
| Kiểm thử Exit qua menu Tray trong luồng tích hợp mới | Chưa xác minh end-to-end |

## 5. Các điểm cần hoàn thiện trước khi chạy tích hợp

Trước khi chạy `Odysseus.vbs`, cần rà soát và hoàn thiện phần điều phối trong `launch-windows.ps1`:

1. Dùng một đối tượng trạng thái dùng chung giữa các callback để tránh các biến trạng thái bị tách scope.
2. Cập nhật timer đúng chu kỳ: 3 giây khi khởi động, 30 giây khi ổn định và 5 giây khi cần retry.
3. Khi health check phục hồi, phải đưa trạng thái Tray trở lại Running.
4. Chỉ ẩn cửa sổ PowerShell sau khi nhận được health check thành công; nếu khởi động lỗi, cửa sổ phải tiếp tục hiển thị để người dùng quan sát.
5. Khi Exit thất bại, không được âm thầm đóng Tray và bỏ lại server đang chạy; cần giữ khả năng thử dừng lại và thông báo rõ ràng.
6. Bảo đảm việc giải phóng Tray an toàn, không gọi dispose lặp gây lỗi.

Các điểm trên cần được xử lý trước lượt kiểm thử tích hợp. Không coi việc Parser PASSED là điều kiện đủ để chạy chính thức.

## 6. Nguyên tắc tài nguyên và an toàn

Trong phạm vi triển khai hiện tại:

- Health check sử dụng endpoint nội bộ `/api/health`, không gọi model hoặc AI.
- Kiểm tra phiên bản chỉ chạy khi người dùng chủ động yêu cầu.
- Không tạo tiến trình monitor độc lập.
- Không tự động pull, checkout hoặc cập nhật mã nguồn Odysseus.
- Không kết thúc tất cả tiến trình Python.
- Không dừng LM Studio.
- Không thay đổi logic AI/provider.
- Chưa đưa ra cam kết CPU/RAM định lượng; cần đo sau khi tích hợp chạy ổn định.

## 7. Kế hoạch công việc tiếp theo

### Bước 1 – Hoàn thiện launcher

Sửa các điểm về state sharing, timer, health recovery, ẩn console và xử lý Exit đã nêu ở Mục 5.

### Bước 2 – Kiểm thử tích hợp

Chạy launcher qua VBS và xác nhận:

- Tray xuất hiện sau khi khởi tạo.
- Trạng thái chuyển từ Starting sang Running sau health check thành công.
- Console chỉ ẩn sau khi server thực sự phản hồi.
- Khi server không phản hồi, Tray chuyển Error và có thể trở lại Running nếu server phục hồi.
- Exit dừng Odysseus và các tiến trình thuộc phiên chạy, không dừng LM Studio.

### Bước 3 – Kiểm thử chức năng phụ

Kiểm tra Open Odysseus và Check version. Check version phải xử lý rõ các trường hợp thiếu commit local, lỗi mạng và commit remote khác biệt; không tự cập nhật phần mềm.

### Bước 4 – Đo tài nguyên

Đo CPU/RAM của launcher khi nhàn rỗi và kiểm tra tần suất polling. Chỉ điều chỉnh chu kỳ khi kết quả thực tế cho thấy cần thiết.

## 8. Kết luận

Giai đoạn 2 đã có nền tảng triển khai: module Tray và module quản lý tiến trình đã được tạo, kiểm thử riêng; cơ chế graceful shutdown đã được xác minh trong một lượt chạy thực tế; launcher đã qua kiểm tra cú pháp sau khi tích hợp.

**Giai đoạn 2 chưa hoàn thành.** Điều kiện hoàn thành là toàn bộ launcher chạy tích hợp ổn định, Tray phản ánh đúng trạng thái trong các tình huống khởi động/lỗi/phục hồi, và Exit đóng sạch phiên Odysseus mà không ảnh hưởng LM Studio.