# Giai đoạn 1 – Khảo sát và thiết kế System Tray cho Odysseus trên Windows

## 1. Mục tiêu

Thiết kế cơ chế quản lý Odysseus trên Windows thông qua System Tray, giúp người dùng:

- Nhận biết ứng dụng đang khởi động, hoạt động, gặp lỗi hay đã dừng.
- Mở giao diện Odysseus nhanh chóng.
- Kiểm tra phiên bản hiện tại và phát hiện phiên bản mới.
- Đóng ứng dụng an toàn, bảo đảm các tiến trình do Odysseus khởi chạy được xử lý đúng cách.

Các thay đổi cần ưu tiên tính ổn định, tiết kiệm tài nguyên và hạn chế ảnh hưởng đến cấu trúc hiện tại của dự án.

## 2. Kết quả khảo sát hiện trạng

### 2.1. Cơ chế khởi động

Hiện tại, `Odysseus.vbs` gọi `launch-windows.ps1` để khởi động ứng dụng.

Launcher PowerShell đảm nhiệm các công việc:

- Kiểm tra phiên bản Python.
- Tạo hoặc kiểm tra môi trường ảo.
- Cài đặt và kiểm tra dependencies.
- Chạy `setup.py`.
- Phát hiện cấu hình CUDA.
- Thiết lập biến môi trường `APP_PORT`.
- Khởi chạy Uvicorn để phục vụ ứng dụng.

Ứng dụng hiện được chạy thông qua lệnh:

```powershell
& $venvPy -m uvicorn app:app --host $BindHost --port $Port
```

Do đó, PowerShell launcher là vị trí phù hợp để quản lý vòng đời ứng dụng và tích hợp System Tray.

### 2.2. Cấu trúc tiến trình

Process tree đã được kiểm tra trong lúc Odysseus hoạt động. Cấu trúc ghi nhận gồm:

```text
PowerShell (launch-windows.ps1)
└── Python (virtual environment)
    └── Python (Uvicorn / app)
        ├── image_gen_server.py
        ├── memory_server.py
        ├── rag_server.py
        └── email_server.py
```

Các tiến trình con cần được nhận diện theo phiên khởi chạy của Odysseus.

**Lưu ý:** Không được kết thúc toàn bộ tiến trình Python trên máy vì có thể ảnh hưởng đến những ứng dụng khác. LM Studio cũng phải được giữ nguyên khi Odysseus dừng.

### 2.3. Các endpoint hiện có

| Endpoint | Chức năng | Hướng sử dụng |
|---|---|---|
| `/api/health` | Kiểm tra tình trạng hoạt động cơ bản | Sử dụng làm heartbeat |
| `/api/ready` | Kiểm tra mức độ sẵn sàng sâu hơn | Không sử dụng để polling định kỳ |
| `/api/version` | Trả về thông tin phiên bản và commit hiện tại | Sử dụng khi kiểm tra phiên bản |

Endpoint `/api/health` phù hợp với việc giám sát định kỳ vì không cần gọi AI, model hoặc thực hiện các tác vụ nặng.

Không nên sử dụng `/api/ready` làm heartbeat vì endpoint này có thao tác kiểm tra sâu hơn, bao gồm ghi và xóa probe file.

### 2.4. Cơ chế shutdown

Dự án đã có các thành phần xử lý shutdown:

- `src/shutdown.py`: quản lý yêu cầu shutdown và đóng tài nguyên.
- `src/app_cli.py`: có cơ chế xử lý tín hiệu dừng và gọi quá trình shutdown runtime.
- FastAPI lifespan: thực hiện xử lý tài nguyên khi ứng dụng kết thúc.

Tuy nhiên, launcher Windows hiện chạy Uvicorn trực tiếp thay vì thông qua `src.app_cli`. Điều này có nghĩa là ứng dụng chưa sử dụng đầy đủ custom shutdown path được triển khai trong `src.app_cli`.

Cần kiểm tra tương thích biến môi trường và cơ chế khởi chạy trước khi quyết định thay đổi cách gọi ứng dụng.

Không sử dụng `os._exit(0)` hoặc phương pháp kết thúc đột ngột tương tự để đóng Odysseus.

## 3. Kiến trúc đề xuất

Ưu tiên tái sử dụng cấu trúc hiện tại, chỉ bổ sung thành phần khi thực sự cần thiết.

| Thành phần | Trách nhiệm |
|---|---|
| `Odysseus.vbs` | Gọi PowerShell launcher |
| `launch-windows.ps1` | Quản lý khởi động, tiến trình, health check, shutdown và vòng đời Tray |
| `scripts/windows-tray.psm1` | Xử lý giao diện System Tray và các menu |
| `config/windows-launcher.json` | Lưu cấu hình giám sát và kiểm tra phiên bản |
| `logs/launcher.log` | Ghi nhận trạng thái chuyển đổi và lỗi của launcher |

Đây là cấu trúc mục tiêu, không bắt buộc phải tạo mới toàn bộ các file nếu có thể tích hợp hợp lý vào thành phần hiện tại.

### Nguyên tắc thiết kế

- Ưu tiên giữ Tray và cơ chế monitoring trong cùng một tiến trình PowerShell.
- Không tạo thêm tiến trình giám sát độc lập nếu không cần thiết.
- Tương thích Windows PowerShell 5.1.
- Sử dụng Windows Forms `NotifyIcon` với chế độ STA.
- Không can thiệp vào LM Studio.
- Không thay đổi logic xử lý AI, model hoặc provider.

## 4. Cơ chế hiển thị PowerShell

PowerShell cần được hiển thị trong quá trình khởi động để người dùng có thể quan sát lỗi phát sinh.

Chỉ ẩn cửa sổ PowerShell sau khi:

1. Quá trình thiết lập môi trường hoàn tất.
2. Server khởi động thành công.
3. Health check xác nhận ứng dụng hoạt động bình thường.

Sau thời điểm này, System Tray trở thành giao diện quản lý chính.

Nếu quá trình khởi động thất bại, cần hiển thị thông báo hoặc ghi log đủ rõ để người dùng xác định nguyên nhân.

File `Odysseus.vbs` hiện tại được giữ nguyên nếu không phát sinh yêu cầu kỹ thuật bắt buộc phải thay đổi.

## 5. Thiết kế System Tray

### 5.1. Các trạng thái

| Trạng thái | Ý nghĩa |
|---|---|
| Starting | Ứng dụng đang khởi động, chưa xác nhận health |
| Running | Health check thành công |
| Error | Tiến trình kết thúc bất thường hoặc health check thất bại sau các lần thử lại |
| Stopped | Phiên Odysseus do launcher quản lý đã dừng |

Biểu tượng Tray cần thể hiện được trạng thái hiện tại để người dùng dễ nhận biết.

### 5.2. Menu chức năng

System Tray dự kiến có các chức năng:

1. **Open Odysseus:** Mở giao diện ứng dụng trên trình duyệt.
2. **System status:** Hiển thị trạng thái hiện tại của ứng dụng.
3. **Check version:** Kiểm tra phiên bản thủ công.
4. **Exit Odysseus:** Đóng ứng dụng an toàn.

### 5.3. Health monitoring

Các thông số ban đầu được đề xuất:

| Thông số | Giá trị |
|---|---:|
| Startup polling interval | 3 giây |
| Health check interval khi hoạt động ổn định | 30 giây |
| Retry interval | 5 giây |
| Request timeout | 3 giây |
| Maximum retries | 3 lần |

Sử dụng `/api/health` để kiểm tra tình trạng hoạt động.

Chỉ ghi log khi trạng thái thay đổi hoặc xuất hiện lỗi. Không ghi log mỗi lần health check thành công nhằm hạn chế thao tác ghi đĩa không cần thiết.

Các thông số trên là giá trị khởi đầu và có thể điều chỉnh sau khi kiểm thử thực tế.

## 6. Kiểm tra phiên bản

Chức năng kiểm tra phiên bản chỉ được thực hiện khi người dùng chọn **Check version** trên System Tray.

Quy trình dự kiến:

1. Đọc thông tin phiên bản cục bộ từ `/api/version`.
2. Lấy commit HEAD mới nhất của repository `odysseus-dev/odysseus`, nhánh `dev`.
3. So sánh `source_commit` của phiên bản đang chạy với commit mới nhất.
4. Hiển thị kết quả cho người dùng.

Các trạng thái kết quả:

| Kết quả | Ý nghĩa |
|---|---|
| Up to date | Phiên bản đang chạy đã cập nhật |
| Update available | Có commit mới hơn trên nhánh `dev` |
| Unable to check | Không thể kết nối hoặc truy vấn thông tin phiên bản |
| Version unknown | Không đủ thông tin để xác định phiên bản |

**Giới hạn chức năng:** Đây chỉ là công cụ kiểm tra thông tin. Không tự động pull, reset, checkout, tải xuống, cài đặt hoặc thay đổi mã nguồn.

Không thực hiện kiểm tra phiên bản tự động theo chu kỳ để tránh các kết nối mạng không cần thiết.

## 7. Quy trình đóng ứng dụng

Khi người dùng chọn **Exit Odysseus**, launcher thực hiện lần lượt:

1. Dừng lịch trình health check.
2. Gửi yêu cầu graceful shutdown bằng cơ chế phù hợp với ứng dụng.
3. Chờ server và các tiến trình thuộc phiên Odysseus kết thúc.
4. Nếu cần, sử dụng phương án fallback đối với những tiến trình đã xác minh thuộc phiên khởi chạy.
5. Giải phóng tài nguyên Tray, timer và các thành phần liên quan.
6. Kết thúc tiến trình quản lý PowerShell.

Các nguyên tắc bắt buộc:

- Không kill toàn bộ tiến trình Python.
- Không kết thúc LM Studio.
- Không đóng các ứng dụng khác trên máy.
- Không sử dụng phương pháp kết thúc tiến trình đột ngột khi chưa thực hiện graceful shutdown.
- Chỉ sử dụng force termination khi đã xác định chính xác tiến trình thuộc phiên Odysseus và quá trình shutdown thông thường không thành công.

## 8. Nguyên tắc tối ưu tài nguyên

Thiết kế cần tuân thủ các nguyên tắc:

- Không gọi AI hoặc model trong quá trình health check.
- Không thực hiện web search hoặc tác vụ nặng để xác định trạng thái ứng dụng.
- Hạn chế tần suất polling.
- Không tạo thêm monitor process nếu có thể tích hợp vào launcher.
- Không sử dụng Windows Service nếu chưa có nhu cầu thực tế.
- Hạn chế ghi log liên tục và cần có cơ chế giới hạn dung lượng hoặc xoay vòng log.
- Không tự động kiểm tra phiên bản qua mạng.
- Không cài thêm thư viện nếu Windows PowerShell và WinForms đã đáp ứng được yêu cầu.

Mục tiêu là duy trì mức sử dụng CPU gần như không đáng kể khi ứng dụng ở trạng thái nhàn rỗi. Mức sử dụng RAM và tài nguyên thực tế cần được đo sau khi triển khai, không giả định trước một con số cố định.

## 9. Các vấn đề kỹ thuật cần xác minh khi triển khai

Trước khi bắt đầu thay đổi code, cần xác minh:

1. Khả năng sử dụng `src.app_cli` thay cho lệnh Uvicorn trực tiếp trong launcher.
2. Tính tương thích của `APP_BIND`, `APP_PORT` và các tham số khởi chạy.
3. Khả năng nhận diện đầy đủ tiến trình con thuộc phiên Odysseus trên Windows.
4. Khả năng gửi yêu cầu graceful shutdown và xác nhận toàn bộ tiến trình đã kết thúc.
5. Tính tương thích của WinForms NotifyIcon với PowerShell 5.1 và chế độ STA.
6. Cơ chế lấy commit mới nhất từ GitHub mà không yêu cầu thay đổi mã nguồn cục bộ.

Không thay đổi các thành phần này chỉ dựa trên giả định. Cần kiểm tra trước khi triển khai.

## 10. Phạm vi và tiêu chí hoàn thành Giai đoạn 1

### Phạm vi

Giai đoạn 1 chỉ tập trung vào:

- Khảo sát launcher và cấu trúc tiến trình.
- Xác định endpoint phù hợp.
- Đánh giá cơ chế shutdown hiện có.
- Thống nhất kiến trúc System Tray.
- Xác định quy trình monitoring, version check và Exit.
- Xác định các nguyên tắc tối ưu tài nguyên.

Giai đoạn này không thực hiện thay đổi code hoặc can thiệp vào logic AI của ứng dụng.

### Tiêu chí hoàn thành

- Đã xác định được vị trí phù hợp để tích hợp System Tray.
- Đã xác định endpoint phục vụ health monitoring.
- Đã khảo sát process tree và các tiến trình liên quan.
- Đã xác định các điểm cần lưu ý đối với graceful shutdown.
- Đã thống nhất chức năng và trạng thái của System Tray.
- Đã thống nhất nguyên tắc kiểm tra phiên bản và đóng ứng dụng.
- Đã xác định các yêu cầu tối ưu tài nguyên và phạm vi thay đổi.

**Kết luận:** Giai đoạn 1 hoàn thành ở mức khảo sát và thiết kế. Các thay đổi code sẽ được thực hiện trong giai đoạn tiếp theo sau khi kế hoạch triển khai được thông qua.
