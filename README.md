# Local AI on laptop with Odysseus

Repo này lưu tài liệu và mã nguồn tùy chỉnh phục vụ quá trình thiết lập Odysseus native trên máy Windows cá nhân của tôi. Dự án này sẽ giải quyết vân đề cho người dùng bản native window, không còn tốn quá nhiều tài nguyên như docker, đóng tắt, và cập nhật được tích hợp qua system tray. 
Lưu ý: Các thành phần khác của Odysseus vẫn sẽ hoạt động dựa trên repo gốc.

## Các file tùy chỉnh đang dùng trên máy

Các file trong thư mục `windows/` là các script hỗ trợ đã được tích hợp hoặc chuẩn bị tích hợp vào bản Odysseus trên máy Windows:

| File trong repo | Vị trí sử dụng trên máy | Chức năng |
|---|---|---|
| `windows/Odysseus.vbs` | Thư mục gốc của Odysseus | Khởi chạy PowerShell launcher. |
| `windows/launch-windows.ps1` | Thư mục gốc của Odysseus | Khởi chạy ứng dụng, kiểm tra tình trạng hoạt động và phối hợp với System Tray. |
| `windows/scripts/check_no_orjson.py` | `scripts/` trong thư mục gốc Odysseus | Kiểm tra môi trường Python và dependency graph, ngăn các package `orjson`, `chromadb` và `chromadb-client` xuất hiện ngoài dự kiến. |
| `windows/scripts/windows-process.psm1` | `scripts/` trong thư mục gốc Odysseus | Quản lý tiến trình server và hỗ trợ tắt server an toàn. |
| `windows/scripts/windows-mutex.psm1` | `scripts/` trong thư mục gốc Odysseus | Quản lý Mutex đơn phiên bản và tiếp quản Mutex bị abandoned sau crash. |
| `windows/scripts/windows-tray.psm1` | `scripts/` trong thư mục gốc Odysseus | Quản lý biểu tượng System Tray và các thao tác Open, Check version, Exit. |

**Lưu ý:** Các file trong repo là bản lưu trữ và theo dõi những phần tùy chỉnh đang được sử dụng hoặc chuẩn bị sử dụng trên máy cá nhân; chúng không phải một bộ cài đặt độc lập. Cấu trúc thư mục `windows/` ở repo chỉ dùng để sắp xếp mã nguồn. Khi sử dụng, các file được đặt vào những vị trí tương ứng trong thư mục cài đặt Odysseus thực tế. Một số đường dẫn trong script cũng được cấu hình theo môi trường máy hiện tại.

## Kiểm thử

Chạy bài kiểm thử Mutex độc lập bằng Windows PowerShell 5.1 hoặc PowerShell 7. Lệnh dưới đây dùng Windows PowerShell 5.1:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\windows\tests\test-mutex-recovery.ps1
```

Nếu dùng PowerShell 7, thay `powershell.exe` bằng `pwsh.exe`. Bài kiểm thử tự dùng đúng executable của phiên PowerShell hiện tại để tạo tiến trình phụ giữ Mutex, cưỡng bức kết thúc tiến trình đó, rồi xác nhận khả năng tiếp quản Mutex abandoned và giải phóng đúng cách. Khi launcher cũ bị crash nhưng server vẫn khỏe, launcher mới sẽ lấy lại Mutex, tìm PID đang lắng nghe trên cổng cấu hình và khôi phục System Tray mà không khởi động server thứ hai.

## Tài liệu dự án

- [Kế hoạch giám sát trên Windows](notes/windows-monitoring-plan.md)
- [Giai đoạn 1 – Khảo sát và thiết kế](notes/Giai%20%C4%91o%E1%BA%A1n%201.md)
- [Giai đoạn 2 – Triển khai System Tray và quản lý tiến trình](notes/Giai%20%C4%91o%E1%BA%A1n%202.md)
- [Giai đoạn 3 – Cập nhật upstream](notes/Giai%20%C4%91o%E1%BA%A1n%203.md)
- [Đánh giá ChromaDB trên Windows](notes/chromadb-windows.md)


## Cập nhật định hướng hiện tại – 27/12/2026

Dự án đã chuyển sang hướng tối giản: ưu tiên launcher native Windows chính thức của Odysseus, không tiếp tục duy trì bộ Windows integration tùy chỉnh gồm Mutex, process manager và System Tray trong giai đoạn hiện tại.

- Người dùng đã xác nhận Odysseus chạy được khi gọi trực tiếp `launch-windows.ps1` upstream.
- Các báo cáo Giai đoạn 1–3 vẫn được giữ nguyên để lưu lịch sử khảo sát, triển khai và cập nhật upstream; chúng không còn là kiến trúc mục tiêu hiện tại.
- Dự kiến chỉ giữ shortcut Desktop, icon, VBS gọi tối giản và một PowerShell wrapper mỏng nếu cần. Launcher `launch-windows.ps1` upstream không bị chỉnh sửa.
- Chỉ loại bỏ test dành riêng cho các module Windows tùy chỉnh đã ngừng sử dụng; giữ `tests/test_launch_windows.ps1` và các test cốt lõi/upstream.
- Việc dọn file, di chuyển icon, tạo wrapper và kiểm thử shortcut mới chưa được thực hiện.

Báo cáo chi tiết và các bước tiếp theo: [Giai đoạn 4 – Chuyển hướng native Windows tối giản](notes/Giai%20%C4%91o%E1%BA%A1n%204%20%E2%80%93%20Chuy%E1%BB%83n%20h%C6%B0%E1%BB%9Bng%20native%20Windows%20t%E1%BB%91i%20gi%E1%BA%A3n.md).

> Ghi chú: Phần mô tả các file Windows tùy chỉnh và bài kiểm thử Mutex ở những mục phía trên là thông tin lịch sử của giai đoạn trước. Trạng thái và định hướng mới nhất được ghi tại Giai đoạn 4.


### Đính chính về icon chính thức (27/12/2026)

Icon đã được chọn và sử dụng trong cấu hình Windows trước đây là file upstream `static/icon.ico` của repository `odysseus-dev/odysseus` (16 × 16 px), không phải file ICO riêng trong Downloads. Dung lượng 174 bytes không phải lý do để loại bỏ file này; nhận định ngược lại trong bản ghi Giai đoạn 4 ban đầu đã được đính chính. Shortcut Desktop tại lần kiểm tra gần nhất đang trỏ IconLocation tới `C:\Users\ASUS\Downloads\305418735.ico`, nhưng điều đó không chứng minh đây là nguồn icon đã dùng cho System Tray trước đây. Định hướng hiện tại là dùng lại icon upstream `static/icon.ico` cho shortcut nếu Windows hiển thị đúng.

Người dùng cũng đã thông báo đã dọn các file Windows integration tùy chỉnh cũ trên máy. Việc đối chiếu độc lập danh sách file đã xóa và test còn lại chưa được thực hiện. Chi tiết đính chính nằm ở mục 10 của báo cáo Giai đoạn 4.
