# Local AI on laptop with Odysseus

Repo này lưu tài liệu quá trình thiết lập Odysseus trên Windows và các file hỗ trợ chạy ứng dụng native.

## Windows files

| File | Chức năng |
|---|---|
| `Odysseus.vbs` | Lối tắt khởi chạy PowerShell launcher mà không cần mở lệnh thủ công. |
| `launch-windows.ps1` | Launcher chính: kiểm tra Python, chuẩn bị môi trường, chạy Odysseus, theo dõi health và quản lý System Tray. |
| `windows-process.psm1` | Quản lý tiến trình Odysseus và gửi tín hiệu để tắt server an toàn. |
| `windows-tray.psm1` | Tạo biểu tượng System Tray, cập nhật trạng thái và xử lý các thao tác Open, Check version, Exit. |

Các file trên hiện được lưu trong thư mục `windows/`.

## Notes

- [Kế hoạch giám sát trên Windows](notes/windows-monitoring-plan.md)
- [Giai đoạn 1 – Khảo sát và thiết kế](notes/Giai%20%C4%91o%E1%BA%A1n%201.md)
- [Giai đoạn 2 – Triển khai System Tray và quản lý tiến trình](notes/Giai%20%C4%91o%E1%BA%A1n%202.md)
- [Giai đoạn 3 – Cập nhật upstream](notes/Giai%20%C4%91o%E1%BA%A1n%203.md)
- [Đánh giá ChromaDB trên Windows](notes/chromadb-windows.md)

## Lưu ý

Các file launcher hiện vẫn chứa một số đường dẫn phụ thuộc vào cấu trúc cài đặt trên máy Windows. Cần đồng bộ các đường dẫn trước khi xem bộ file trong repo là bản có thể tải về và chạy ngay.
