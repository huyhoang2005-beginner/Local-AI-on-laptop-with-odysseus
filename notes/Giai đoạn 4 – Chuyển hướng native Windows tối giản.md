# Giai đoạn 4 – Chuyển hướng native Windows tối giản

> **Ngày cập nhật: 27/12/2026**
> **Trạng thái: Đã thống nhất định hướng; chưa triển khai lớp khởi chạy Desktop mới.**
> **Phạm vi:** Ghi lại kết quả xác minh Odysseus native trên Windows và quyết định loại bỏ bộ Windows integration tùy chỉnh cũ. Đây là tài liệu tiến độ bổ sung, không thay thế các báo cáo Giai đoạn 1–3.

## 1. Vì sao dự án chuyển hướng?

Mục tiêu ban đầu là xây dựng một bộ quản lý Windows riêng gồm System Tray, health monitoring, quản lý tiến trình, Mutex và chức năng thoát ứng dụng. Tuy nhiên, quá trình thử nghiệm thực tế cho thấy bộ tùy chỉnh này làm tăng số lớp phải duy trì và khiến việc xác định tiến trình nào đang sở hữu server trở nên phức tạp.

Trong khi đó, launcher chính thức của Odysseus đã có khả năng chạy native trên Windows. Vì vậy, định hướng mới là ưu tiên launcher upstream, chỉ bổ sung lớp tích hợp Desktop thật sự cần thiết và không duy trì một hệ thống quản lý ứng dụng song song.

**Quyết định chính:** Không tiếp tục phát triển System Tray, Windows Mutex hoặc process manager tùy chỉnh trong giai đoạn hiện tại.

## 2. Mục tiêu tổng thể của dự án hiện tại

Thiết lập Odysseus chạy trực tiếp trên Windows laptop, sử dụng LM Studio làm model server, với các nguyên tắc:

- Ưu tiên native Windows; không dùng Docker/WSL nếu launcher upstream đáp ứng được nhu cầu.
- Giữ mã nguồn và quy trình khởi chạy chính thức của upstream.
- Hạn chế thành phần tùy chỉnh, tiến trình nền và chi phí tài nguyên.
- Có thể mở Odysseus từ shortcut Desktop với icon ổn định.
- Không can thiệp hoặc tự động tắt LM Studio.
- Không thay đổi logic AI, Agent Runtime, provider hoặc các chức năng cốt lõi chỉ để giải quyết vấn đề giao diện Windows.
- Các thay đổi tùy chỉnh phải nhỏ, có lý do kỹ thuật rõ ràng và dễ loại bỏ khi upstream cung cấp chức năng tương đương.

## 3. Những gì đã xác minh trên máy Windows

### 3.1. Launcher upstream vẫn hỗ trợ native Windows

Đã khảo sát launcher chính thức `launch-windows.ps1` trên nhánh upstream `dev`. Tại commit được kiểm tra `082ce7eb`, launcher:

- Kiểm tra phiên bản Python và môi trường ảo.
- Kiểm tra/cài dependencies và chạy `setup.py`.
- Thiết lập các biến môi trường cần thiết.
- Khởi chạy ứng dụng trực tiếp bằng Uvicorn:
  
  ```powershell
  & $venvPy -m uvicorn app:app --host $BindHost --port $Port
  ```

- Mặc định sử dụng địa chỉ loopback `127.0.0.1` và cổng `7000`.
- Không yêu cầu Docker hoặc WSL trong luồng launcher này.

Đây là căn cứ để tiếp tục dùng launcher upstream làm cơ chế khởi chạy duy nhất. Việc xác nhận native Windows không đồng nghĩa mọi chức năng phụ thuộc dịch vụ ngoài đã được kiểm chứng đầy đủ.

### 3.2. Đã chạy được bằng launcher chính thức

Ngày 27/12/2026, người dùng xác nhận chạy Odysseus thành công khi gọi trực tiếp:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\launch-windows.ps1
```

Kết quả này xác nhận launcher chính thức có thể khởi động ứng dụng trên máy hiện tại mà không cần bộ Windows integration tùy chỉnh.

### 3.3. Các vấn đề đã gặp trong quá trình chẩn đoán

Trước khi chạy thành công, đã ghi nhận một số hiện tượng:

- Uvicorn từng tồn tại và giữ cổng `127.0.0.1:7000` (PID được ghi nhận lúc đó là `8156`).
- Các yêu cầu HTTP tới `/api/health` và `/` từng timeout trong phiên thử nghiệm đó.
- Khi chạy thêm launcher trong lúc tiến trình cũ còn giữ cổng, Uvicorn mới báo `WinError 10048` (địa chỉ/cổng đã được sử dụng).
- Process tree được truy vết tới PowerShell chạy trực tiếp file upstream `launch-windows.ps1`, sau đó tới Python trong virtual environment và tiến trình Uvicorn.

Các dữ kiện này cho thấy cần tránh khởi chạy nhiều phiên cùng cổng và phải phân biệt tiến trình launcher với tiến trình server. Chúng **không** chứng minh rằng VBS hoặc icon là nguyên nhân duy nhất của lần treo trước đó. Không được tự động kết thúc mọi tiến trình đang dùng cổng 7000 khi chưa xác định đúng phiên Odysseus.

### 3.4. ChromaDB và dịch vụ phụ trợ

Trong log khởi động đã có lần ChromaDB tại localhost:8100 không khả dụng; các chức năng vector RAG/memory tương ứng bị suy giảm. Đây là vấn đề dịch vụ phụ trợ riêng, không phải bằng chứng launcher native thất bại. Tình trạng ChromaDB standalone trên Windows vẫn được theo dõi riêng trong tài liệu [Đánh giá ChromaDB trên Windows](chromadb-windows.md).

## 4. Hiện trạng shortcut và icon Desktop

Đã kiểm tra Desktop thực tế của Windows và xác nhận:

- Desktop được Windows trỏ tới: `C:\Users\ASUS\OneDrive\Máy tính`.
- Shortcut: `Odysseus.lnk`.
- Target hiện tại: `C:\Users\ASUS\odysseus\Odysseus.vbs`.
- Working directory: `C:\Users\ASUS\odysseus`.
- Icon hiện tại: `C:\Users\ASUS\Downloads\305418735.ico`.

File icon `305418735.ico` vẫn tồn tại, dung lượng 432,254 bytes. File `static\icon.ico` trong repository Odysseus chỉ có 174 bytes và chưa được xác minh là icon hợp lệ; không dùng file này thay thế theo suy đoán.

VBS hiện tại gọi trực tiếp launcher upstream bằng PowerShell và dùng chế độ chờ `False`. Đây là cấu hình cũ cần được thay thế khi triển khai lớp khởi chạy tối giản. Chưa có thay đổi nào được thực hiện đối với VBS, shortcut hoặc icon sau lần kiểm tra này.

**Định hướng:** giữ lại hình icon đang dùng, đưa file icon vào vị trí ổn định bên trong thư mục dự án (hoặc thư mục tài nguyên riêng), rồi cập nhật shortcut. Việc di chuyển icon và cập nhật shortcut chưa thực hiện.

## 5. Quyết định loại bỏ Windows integration tùy chỉnh cũ

Các thành phần sau không còn thuộc kiến trúc mục tiêu hiện tại:

| Thành phần cũ | Quyết định | Lý do |
|---|---|---|
| VBS cũ | Thay bằng VBS tối giản khi lớp khởi chạy mới sẵn sàng | Không tiếp tục dùng luồng khởi chạy cũ chưa quản lý rõ vòng đời |
| Windows Mutex module | Loại bỏ | Không cần duy trì khóa instance riêng khi chưa có yêu cầu đã chứng minh |
| Windows process module | Loại bỏ | Không chạy một cơ chế quản lý server song song với upstream |
| Windows Tray module | Loại bỏ khỏi triển khai hiện tại | Tạm dừng System Tray, tránh thêm message loop/timer và logic vòng đời |
| Test riêng cho Mutex/process/Tray tùy chỉnh | Loại bỏ cùng phần triển khai tương ứng | Không giữ test cho mã tùy chỉnh đã quyết định ngừng sử dụng |

Việc loại bỏ áp dụng cho **bộ mã tùy chỉnh trong dự án ghi chú và các bản sao tùy chỉnh tương ứng trên máy**, sau khi xác định đúng file. Không xóa hoặc sửa các thành phần thuộc upstream.

### Những test phải giữ

- Giữ `tests/test_launch_windows.ps1` của upstream.
- Giữ các test chức năng cốt lõi của Odysseus.
- Chỉ xóa test được viết riêng cho Windows Mutex/process/Tray tùy chỉnh đã ngừng sử dụng.
- Không xóa toàn bộ thư mục `tests/` và không xóa test upstream chỉ vì không còn dùng System Tray.

Các thao tác xóa file chưa được thực hiện trong lần cập nhật tài liệu này.

## 6. Kiến trúc tối giản được thống nhất

Luồng dự kiến:

```text
Desktop shortcut (Odysseus.lnk)
    |
    v
Odysseus.vbs (lớp gọi tối giản)
    |
    v
Odysseus-Start.ps1 (điều phối khởi chạy, nếu cần)
    |
    v
launch-windows.ps1 (upstream, không chỉnh sửa)
    |
    v
Uvicorn / Odysseus
```

Trách nhiệm dự kiến:

| Thành phần | Trách nhiệm |
|---|---|
| `Odysseus.lnk` | Shortcut Desktop, working directory và icon |
| `Odysseus.vbs` | Gọi lớp điều phối PowerShell; không quản lý server |
| `Odysseus-Start.ps1` | Kiểm tra trạng thái cần thiết, gọi launcher upstream, chờ trạng thái sẵn sàng và mở giao diện nếu phù hợp |
| `launch-windows.ps1` upstream | Kiểm tra môi trường, setup và chạy Uvicorn; giữ nguyên mã nguồn upstream |

Tên và cấu trúc file điều phối có thể được chốt khi triển khai. Chưa tạo `Odysseus-Start.ps1` và chưa thay VBS hiện tại.

### Nguyên tắc xử lý instance và cổng

- Không tạo server thứ hai nếu phiên Odysseus hiện tại đã hoạt động.
- Không coi việc cổng 7000 đang mở là bằng chứng đủ để kết luận server khỏe.
- Nếu cổng đang bị chiếm nhưng không xác định được chủ sở hữu hoặc health endpoint không phản hồi, hiển thị lỗi rõ ràng và dừng; không tự động kill PID.
- Chỉ mở trình duyệt sau khi có tín hiệu xác nhận ứng dụng sẵn sàng phù hợp.
- Không tự động restart hoặc tự ý dừng tiến trình chưa xác định quyền sở hữu.
- Giữ cửa sổ console trong giai đoạn khởi động để người dùng nhìn thấy lỗi; chưa quyết định ẩn console ở giai đoạn này.

## 7. Phạm vi chưa triển khai và việc tiếp theo

### Bước 1 – Dọn bộ tùy chỉnh cũ

- [ ] Đối chiếu chính xác file VBS cũ, Mutex, process, Tray và các test tùy chỉnh đang có trên máy.
- [ ] Loại bỏ các module tùy chỉnh cũ không còn được dùng.
- [ ] Loại bỏ test riêng tương ứng.
- [ ] Giữ nguyên launcher upstream, upstream tests và core tests.
- [ ] Kiểm tra không còn file/đường dẫn nào tham chiếu tới module đã loại bỏ.

### Bước 2 – Khôi phục icon và shortcut Desktop

- [ ] Giữ hình icon `305418735.ico` hiện tại.
- [ ] Chuyển icon vào vị trí ổn định trong thư mục Odysseus.
- [ ] Cập nhật shortcut trong Desktop thực tế của OneDrive.
- [ ] Kiểm tra shortcut trỏ đúng VBS mới và working directory đúng.

### Bước 3 – Xây lớp khởi chạy tối giản

- [ ] Thiết kế VBS mới chỉ làm nhiệm vụ gọi PowerShell wrapper.
- [ ] Tạo `Odysseus-Start.ps1` nếu cần thiết.
- [ ] Giữ nguyên `launch-windows.ps1` upstream.
- [ ] Xử lý trường hợp Odysseus đã chạy để không tạo instance thứ hai.
- [ ] Không tự ý kill tiến trình chiếm cổng 7000.
- [ ] Chỉ mở trình duyệt sau khi xác nhận server phản hồi.

### Bước 4 – Kiểm thử đúng phạm vi

- [ ] Kiểm tra cú pháp VBS và PowerShell wrapper.
- [ ] Khởi chạy bằng shortcut Desktop.
- [ ] Xác nhận giao diện phản hồi qua HTTP.
- [ ] Nhấn shortcut lần hai và xác nhận không tạo server thứ hai.
- [ ] Kiểm tra trường hợp cổng 7000 bị chiếm bởi tiến trình không xác định: launcher phải báo lỗi an toàn, không kill tiến trình.
- [ ] Đóng ứng dụng theo cách phù hợp với launcher upstream và xác minh trạng thái tiến trình.
- [ ] Xác nhận LM Studio vẫn hoạt động độc lập.

Không chạy lại toàn bộ test suite chỉ vì thay đổi shortcut/VBS. Chỉ chạy các kiểm tra tương ứng với phần vừa thay đổi, đồng thời giữ nguyên test upstream.

## 8. Trạng thái tổng hợp tại ngày 27/12/2026

| Hạng mục | Trạng thái |
|---|---|
| Xác minh upstream launcher hỗ trợ native Windows | Đã khảo sát |
| Chạy Odysseus trực tiếp bằng upstream launcher | Người dùng xác nhận chạy được |
| Giữ launcher upstream làm cơ chế khởi chạy chính | Đã thống nhất |
| Ngừng định hướng System Tray tùy chỉnh | Đã thống nhất |
| Loại bỏ Mutex/process/Tray và test riêng | Đã thống nhất, chưa dọn file |
| Kiểm tra shortcut Desktop thực tế | Đã hoàn thành |
| Xác định file icon hiện tại | Đã hoàn thành; file còn tồn tại |
| Di chuyển icon và cập nhật shortcut | Chưa thực hiện |
| Tạo VBS mới và wrapper tối giản | Chưa thực hiện |
| Kiểm thử khởi chạy qua shortcut mới | Chưa thực hiện |
| Xác minh đầy đủ các chức năng phụ thuộc ChromaDB | Chưa hoàn thành |

## 9. Kết luận

Dự án chuyển từ mục tiêu xây dựng một bộ Windows manager có System Tray sang mục tiêu thực tế và ít rủi ro hơn: **chạy Odysseus native bằng launcher upstream, giữ shortcut Desktop có icon ổn định và chỉ duy trì một lớp khởi chạy Windows thật mỏng nếu cần**.

Giai đoạn tiếp theo không phải phát triển thêm tính năng Tray. Ưu tiên là dọn phần tùy chỉnh cũ một cách có kiểm soát, khôi phục icon/shortcut và làm cho việc mở Odysseus từ Desktop ổn định mà không tạo tiến trình trùng lặp.

Tài liệu Giai đoạn 1–3 được giữ lại như lịch sử khảo sát, triển khai và cập nhật upstream. Báo cáo Giai đoạn 4 này ghi nhận quyết định kiến trúc mới nhất; không xóa hoặc viết lại các kết quả lịch sử trước đó.


## 10. Đính chính và cập nhật sau khi đối chiếu lịch sử icon (27/12/2026)

### 10.1. Nguồn icon chính thức đã được xác nhận từ trao đổi trước

Đính chính nhận định ở mục 4: file `C:\Users\ASUS\odysseus\static\icon.ico` không phải một file không rõ nguồn gốc cần loại bỏ chỉ vì dung lượng 174 bytes.

Trong trao đổi ngày 21/12/2026, đã xác nhận:

- Nguồn: repository chính thức `odysseus-dev/odysseus`.
- Đường dẫn upstream: `static/icon.ico`.
- Kích thước hình được ghi nhận: 16 × 16 px.
- Người dùng đã chọn dùng file chính thức trong repository thay vì một file ICO riêng.
- Mã System Tray cũ đã được cấu hình đọc `static\icon.ico` và sau đó người dùng xác nhận icon hoạt động.

Do đó, dung lượng 174 bytes không phải căn cứ để kết luận file không hợp lệ. Nhận định trước đây khuyên không sử dụng file này là không chính xác và được rút lại.

### 10.2. Phân biệt icon upstream với đường dẫn icon của shortcut hiện tại

Lần kiểm tra shortcut Desktop ngày 27/12 cho thấy trường `IconLocation` của `Odysseus.lnk` đang trỏ tới `C:\Users\ASUS\Downloads\305418735.ico`. Đây chỉ là cấu hình icon của shortcut tại thời điểm kiểm tra; không chứng minh file Downloads là nguồn icon chính thức đã dùng cho System Tray trước đây.

Định hướng đã thống nhất vẫn là dùng icon chính thức `static/icon.ico` của Odysseus. Khi cập nhật shortcut, cần trỏ trực tiếp tới file này nếu định dạng/Windows shell hiển thị đúng; không cần phụ thuộc file ICO trong Downloads.

### 10.3. Cập nhật việc dọn mã tùy chỉnh

Sau khi thống nhất loại bỏ Windows Mutex, process manager, System Tray và các test riêng tương ứng, người dùng đã thông báo đã dọn các file tùy chỉnh cũ trên máy. Báo cáo ghi nhận đây là thao tác người dùng đã thực hiện; danh sách file đã xóa và tình trạng test còn lại chưa được kiểm tra độc lập trong phiên này.

Các test upstream và test cốt lõi vẫn phải được giữ nguyên, đặc biệt `tests/test_launch_windows.ps1`.

### 10.4. Trạng thái icon sau đính chính

- [x] Đã xác định lại nguồn icon chính thức là `static/icon.ico`.
- [x] Đã khôi phục quyết định cũ: ưu tiên icon upstream, không dùng file ICO tải riêng làm nguồn mặc định.
- [ ] Chưa cập nhật `Odysseus.lnk` để dùng icon upstream.
- [ ] Chưa kiểm tra hiển thị icon sau khi cập nhật shortcut.
