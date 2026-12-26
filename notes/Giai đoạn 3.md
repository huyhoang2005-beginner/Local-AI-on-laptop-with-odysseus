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
