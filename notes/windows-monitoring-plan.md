# Kế hoạch thiết kế hệ thống giám sát Odysseus trên Windows

> **Trạng thái cập nhật 26/12/2026:** Thiết kế ban đầu đã được khảo sát và triển khai qua Giai đoạn 1 và Giai đoạn 2. Tài liệu này được giữ lại làm bản thiết kế nền; các chi tiết thực tế và kết quả kiểm thử được ghi trong hai báo cáo giai đoạn tương ứng.  
> **Phạm vi:** Ghi chú kế hoạch sử dụng Odysseus trên Windows. Tài liệu này không chứa mã nguồn và không phải bản fork của Odysseus.

## 1. Mục tiêu

Xây dựng một lớp quản lý nhẹ trên Windows để người dùng có thể:

- Biết Odysseus đang khởi động, hoạt động, gặp lỗi hay đã dừng.
- Theo dõi trạng thái ứng dụng từ biểu tượng System Tray.
- Mở giao diện Odysseus từ System Tray.
- Chủ động kiểm tra phiên bản/commit mới trên GitHub.
- Tắt Odysseus theo quy trình có kiểm soát, không phải tự tìm và kết thúc tiến trình trong Task Manager.

Thiết kế phải ưu tiên mức tiêu thụ CPU, RAM, ổ đĩa và mạng thấp khi ứng dụng nhàn rỗi.

## 2. Phạm vi và giới hạn

### Bao gồm

- Tận dụng điểm khởi chạy hiện tại là `Odysseus.vbs`.
- Điều chỉnh lớp quản lý khởi chạy Windows trong `launch-windows.ps1` nếu kiểm tra thực tế cho thấy phù hợp.
- Bổ sung System Tray để hiển thị trạng thái và cung cấp các thao tác.
- Health check nhẹ để xác nhận server thực sự phản hồi.
- Kiểm tra phiên bản theo yêu cầu của người dùng.
- Dừng ứng dụng và dọn dẹp tài nguyên an toàn.
- Ghi log có giới hạn dung lượng.

### Không bao gồm

- Không chỉnh sửa chức năng tìm kiếm web, You.com, DuckDuckGo hoặc SearXNG.
- Không thay đổi logic AI, Agent Runtime hay mã nguồn lõi Odysseus nếu không có lý do kỹ thuật bắt buộc.
- Không tự động tải xuống, cập nhật, pull, reset hoặc checkout mã nguồn.
- Không tắt LM Studio khi thoát Odysseus.
- Không tạo dịch vụ Windows hoặc tiến trình nền thường trú riêng nếu có thể tránh.
- Repo ghi chú này không chứa code, không chứa bản sao mã nguồn Odysseus và không phải fork.

## 3. Kiến trúc dự kiến

Luồng khởi chạy:

1. Người dùng chạy `Odysseus.vbs`.
2. VBS gọi `launch-windows.ps1` như hiện tại.
3. PowerShell quản lý khởi động server Odysseus và nạp thành phần System Tray.
4. Thành phần giám sát kiểm tra trạng thái server bằng endpoint phù hợp, sau khi endpoint được xác minh.
5. Người dùng tương tác với Odysseus qua giao diện web hoặc menu System Tray.

Nguyên tắc: ưu tiên dùng chung tiến trình quản lý PowerShell hiện có; không tạo thêm một tiến trình PowerShell riêng chỉ để giữ biểu tượng Tray. Chỉ chọn cách triển khai sau khi kiểm tra tương thích Windows/.NET và vòng đời tiến trình hiện tại.

## 4. Các file dự kiến

| Đường dẫn | Vai trò dự kiến | Ghi chú |
|---|---|---|
| `Odysseus.vbs` | Điểm khởi chạy | Giữ đơn giản; ưu tiên giữ nguyên nội dung hiện tại |
| `launch-windows.ps1` | Điều phối vòng đời ứng dụng | Chỉ sửa sau khi kiểm tra cách server đang được khởi chạy |
| `scripts/windows-tray.psm1` | System Tray, menu và hiển thị trạng thái | Module được nạp bởi PowerShell quản lý; không mặc định là tiến trình riêng |
| `config/windows-launcher.json` | Cấu hình chu kỳ kiểm tra, timeout và nguồn phiên bản | Có giá trị mặc định; không chứa API key hay bí mật |
| `logs/launcher.log` | Nhật ký sự kiện và lỗi | Tự tạo khi cần; phải có giới hạn dung lượng/luân phiên |

Đây là cấu trúc đề xuất, chưa phải danh sách file đã tạo. Có thể gộp hoặc bỏ file nếu cấu trúc hiện tại đã có thành phần tương đương. Không tạo thư mục/file chỉ để làm đẹp kiến trúc.

## 5. System Tray

Menu dự kiến:

- **Mở giao diện:** mở địa chỉ giao diện Odysseus đang được cấu hình.
- **Trạng thái hệ thống:** cho biết trạng thái hiện tại và thông tin lỗi gần nhất nếu có.
- **Kiểm tra phiên bản:** so sánh phiên bản/commit local với nguồn GitHub đã cấu hình.
- **Thoát Odysseus:** yêu cầu ứng dụng dừng an toàn rồi dọn dẹp launcher.

Trạng thái dự kiến:

| Trạng thái | Ý nghĩa |
|---|---|
| Starting | Đang khởi động; chưa xác nhận server sẵn sàng |
| Running | Health check thành công |
| Error | Tiến trình dừng bất thường hoặc server liên tục không phản hồi |
| Stopped | Ứng dụng và các thành phần do launcher quản lý đã dừng |

Không được coi tiến trình Python còn tồn tại là bằng chứng duy nhất cho trạng thái Running.

## 6. Giám sát và cấu hình ban đầu

Các giá trị dưới đây chỉ là thông số khởi đầu để đánh giá, không phải cam kết cuối cùng:

| Tham số | Giá trị dự kiến |
|---|---:|
| Chu kỳ kiểm tra trong lúc khởi động | 3 giây |
| Chu kỳ health check khi hoạt động ổn định | 30 giây |
| Khoảng cách giữa các lần thử lại khi lỗi | 5 giây |
| Số lần thử lại liên tiếp | 3 |
| Timeout mỗi health check | 3 giây |

Yêu cầu:

- Chỉ gọi endpoint HTTP nội bộ, nhẹ và không tạo tác vụ AI.
- Không gửi prompt, không gọi model và không thực hiện tìm kiếm web.
- Xác minh endpoint và mã phản hồi thực tế trước khi cấu hình.
- Có thể tăng khoảng cách kiểm tra khi ứng dụng đã ổn định nếu vẫn phát hiện lỗi đủ nhanh.
- Chỉ ghi log khi trạng thái thay đổi hoặc có lỗi; không ghi mỗi lần polling thành công.
- Nếu file cấu hình thiếu hoặc sai định dạng, dùng giá trị mặc định an toàn và ghi nhận lỗi cấu hình.

## 7. Kiểm tra phiên bản

Chức năng kiểm tra phiên bản chỉ chạy khi người dùng chọn **Kiểm tra phiên bản** trên System Tray.

Nguồn so sánh dự kiến:

- Phiên bản local: ưu tiên Git commit SHA hiện tại của bản cài đặt; nếu không có Git metadata thì hiển thị Version unknown.
- Phiên bản remote: repository `odysseus-dev/odysseus`, nhánh `dev` (cần xác nhận đây vẫn là nhánh người dùng muốn theo dõi khi triển khai).
- So sánh SHA local và SHA mới nhất trên nhánh remote, không chỉ dựa vào GitHub Releases.

Kết quả có thể hiển thị:

- **Up to date:** local đang trùng commit remote.
- **Update available:** remote có commit mới hơn.
- **Unable to check:** không kết nối được GitHub hoặc API gặp lỗi.
- **Version unknown:** không xác định được commit local/remote.

Chức năng này chỉ thông báo. Không tự động tải, cài đặt hoặc thay đổi mã nguồn. Không chạy kiểm tra mạng định kỳ.

## 8. Quy trình tắt ứng dụng

Khi chọn **Thoát Odysseus**:

1. Ngừng tạo các lượt health check mới.
2. Gửi yêu cầu shutdown theo cơ chế chính thức/được xác minh của Odysseus.
3. Chờ tiến trình do launcher khởi chạy kết thúc trong thời gian giới hạn.
4. Nếu không dừng được, chỉ xử lý dự phòng đối với tiến trình mà launcher xác định chắc chắn thuộc phiên khởi chạy của nó.
5. Đóng biểu tượng System Tray, giải phóng tài nguyên và ghi log.
6. Kết thúc tiến trình PowerShell quản lý.

Không được kết thúc tùy tiện mọi tiến trình Python trên máy. LM Studio và các tiến trình không thuộc phiên Odysseus phải tiếp tục hoạt động.

## 9. Nguyên tắc tối ưu tài nguyên

- Không chạy vòng lặp kiểm tra quá dày.
- Không tạo tiến trình giám sát độc lập nếu có thể dùng chung launcher.
- Không cài thêm thư viện nặng hoặc dịch vụ Windows nếu không cần thiết.
- Không chạy kiểm tra phiên bản tự động.
- Không ghi log liên tục.
- Không để lại tiến trình nền sau khi thoát.
- Đo CPU/RAM thực tế khi nhàn rỗi; không đưa ra cam kết định lượng trước khi đo.
- Không làm ảnh hưởng đến LM Studio hoặc hoạt động AI của Odysseus.

## 10. Các giai đoạn triển khai

### Giai đoạn 1 — Khảo sát hiện trạng

**Trạng thái: Hoàn thành.** Kết quả khảo sát được ghi tại [Giai đoạn 1](Giai%20%C4%91o%E1%BA%A1n%201.md).

- Kiểm tra nội dung VBS và PowerShell launcher.
- Xác định chính xác tiến trình server được tạo ra và cách theo dõi PID.
- Xác định endpoint health check, cổng và cách xác nhận server sẵn sàng.
- Xác định cơ chế shutdown hiện có.
- Xác nhận nhánh GitHub cần theo dõi cho kiểm tra phiên bản.

**Điều kiện hoàn thành:** có sơ đồ vòng đời tiến trình và xác định được cách tích hợp ít xâm lấn nhất.

### Giai đoạn 2 — System Tray và trạng thái

**Trạng thái: Hoàn thành.** System Tray, health monitoring, quản lý tiến trình, Check version và Exit đã được triển khai; xem [Giai đoạn 2](Giai%20%C4%91o%E1%BA%A1n%202.md) để biết kết quả kiểm thử và giới hạn xác minh.

- Tạo biểu tượng Tray và menu cơ bản.
- Hiển thị Starting, Running, Error và Stopped dựa trên tín hiệu đã xác minh.
- Bổ sung health check nhẹ.
- Kiểm tra không tạo tiến trình giám sát thừa.

**Điều kiện hoàn thành:** trạng thái hiển thị đúng trong các tình huống khởi động thành công, khởi động lỗi và server mất phản hồi.

### Giai đoạn 3 — Kiểm tra phiên bản

**Trạng thái: Đã hoàn thành một phần trong Giai đoạn 2.** Chức năng Check version hiện chỉ kiểm tra và so sánh commit, chưa thực hiện cập nhật. Phần xác nhận và cập nhật upstream được chuyển sang [Giai đoạn 3](Giai%20%C4%91o%E1%BA%A1n%203.md).

- Lấy commit local.
- Truy vấn commit remote trên nhánh đã thống nhất.
- Hiển thị kết quả và lỗi kết nối.
- Xác nhận không có thao tác cập nhật tự động.

**Điều kiện hoàn thành:** người dùng có thể chủ động kiểm tra và nhận kết quả rõ ràng mà không làm thay đổi bản cài đặt.

### Giai đoạn 4 — Shutdown, log và đo tài nguyên

**Trạng thái: Shutdown cơ bản đã hoàn thành trong Giai đoạn 2;** các hạng mục giới hạn/luân phiên log và đo CPU/RAM định lượng chưa được xác nhận hoàn tất.

- Hoàn thiện thao tác thoát.
- Kiểm tra không còn tiến trình do launcher quản lý sau khi thoát.
- Bổ sung giới hạn log.
- Đo CPU/RAM khi nhàn rỗi và khi thực hiện health check.
- Chỉ kiểm thử các chức năng thuộc phạm vi thay đổi, không chạy lại toàn bộ bài kiểm tra Odysseus.

**Điều kiện hoàn thành:** ứng dụng dừng sạch, LM Studio vẫn chạy và chi phí tài nguyên nền ở mức thấp theo kết quả đo.

## 11. Rủi ro cần xác minh trước khi triển khai

- Endpoint health check có thể chưa tồn tại hoặc không phản ánh đầy đủ trạng thái sẵn sàng.
- Cách launcher hiện tại tạo tiến trình có thể khiến việc dừng tiến trình con cần xử lý riêng.
- PowerShell/Windows Forms cần tương thích với phiên bản Windows và .NET đang dùng.
- Git metadata có thể không có trong một số cách đóng gói/cài đặt.
- GitHub API có thể tạm thời không truy cập được; khi đó phải hiển thị Unable to check thay vì kết luận phiên bản đã mới nhất.

## 12. Quy tắc thay đổi

- Ưu tiên thay đổi nhỏ, có thể hoàn nguyên.
- Không chỉnh sửa mã nguồn lõi nếu lớp launcher giải quyết được vấn đề.
- Không sửa VBS nếu không có lý do kỹ thuật cụ thể.
- Trước khi sửa, ghi nhận trạng thái file hiện tại và xác định cách khôi phục.
- Chỉ triển khai sau khi người dùng duyệt kế hoạch khảo sát và phương án thay đổi.
- Kiểm tra đúng chức năng vừa thay đổi; không mở rộng phạm vi kiểm thử không cần thiết.

---

**Trạng thái hiện tại:** Thiết kế ban đầu đã được triển khai ở phạm vi Giai đoạn 1 và Giai đoạn 2. Tài liệu này không còn là kế hoạch chưa triển khai; dùng các báo cáo giai đoạn để theo dõi trạng thái thực tế. Việc cập nhật upstream thuộc Giai đoạn 3 và chưa triển khai.
