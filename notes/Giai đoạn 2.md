# Giai đoạn 2 – Triển khai System Tray và quản lý trạng thái Odysseus trên Windows

> **Trạng thái cập nhật 21/12/2026:** Tích hợp launcher đã chạy ổn định trong các kiểm thử thực tế đã thực hiện; hiện chờ hoàn tất một số bài kiểm thử cuối cùng trước khi chốt Giai đoạn 2.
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

**Kết quả kiểm thử:** Ngoài kiểm thử module độc lập, Tray đã được xác nhận hoạt động trong launcher tích hợp: biểu tượng xuất hiện, trạng thái Running hiển thị đúng, Open mở giao diện, Check version trả về thông tin commit mới nhất và Exit gọi quy trình dừng ứng dụng.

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

---

## 9. Cập nhật tiến độ tích hợp thực tế – 21/12/2026

Phần này cập nhật và thay thế các nhận định “chưa kiểm thử tích hợp” ở những mục phía trên nếu có khác biệt. Đây là kết quả người dùng trực tiếp chạy và xác nhận trên máy Windows của mình.

### 9.1. Kết quả đã xác nhận

| Hạng mục | Kết quả |
|---|---|
| Khởi chạy Odysseus qua VBS và PowerShell launcher | Hoạt động |
| System Tray xuất hiện trong lúc ứng dụng chạy | Đã xác nhận |
| Hiển thị trạng thái Running | Đã xác nhận |
| Thứ tự menu Tray | Đã chỉnh: Status nằm đầu menu |
| Tên menu | Đã rút gọn thành Open và Exit |
| Open | Mở giao diện Odysseus bình thường |
| Tự động mở trình duyệt sau health check đầu tiên | Hoạt động; đã kiểm tra không tự mở tab trùng sau khi chờ |
| Check version | Hoạt động, hiển thị cả commit mới nhất trên upstream |
| Exit | Dừng Odysseus thành công qua Tray |
| Graceful shutdown | Đã xác nhận ở các lượt kiểm thử trước; không dùng kill toàn bộ Python |
| LM Studio | Không bị dừng khi thoát Odysseus |
| Ẩn cửa sổ PowerShell sau khi ứng dụng khỏe | Hoạt động sau khi đổi Default terminal application của Windows Terminal sang Windows Console Host |

### 9.2. Ghi nhận về lỗi ẩn cửa sổ console

Trong quá trình tích hợp, cửa sổ PowerShell không ẩn dù launcher đã gọi `GetConsoleWindow()` và `ShowWindow()`. Kiểm tra cho thấy môi trường terminal đang sử dụng ảnh hưởng đến handle cửa sổ console mà Windows API trả về.

Sau khi đặt **Default terminal application = Windows Console Host** trong Windows Terminal Settings → Startup, người dùng xác nhận chức năng ẩn cửa sổ hoạt động trở lại.

Kết luận kỹ thuật ở mức đã xác minh: cấu hình terminal host là yếu tố liên quan trực tiếp đến hiện tượng trên máy này. Chưa có bằng chứng xác định chính xác sự kiện nào trước đó đã làm thay đổi cấu hình mặc định; không kết luận chắc chắn rằng một bản cập nhật Windows cụ thể là nguyên nhân.

Không cần viết lại cơ chế launcher chỉ để xử lý vấn đề này khi cấu hình hiện tại đã hoạt động.

### 9.3. Trạng thái hiện tại

Các chức năng cốt lõi của launcher và System Tray hiện đã vận hành ổn định trong những lượt thử đã thực hiện. Dự án đang ở giai đoạn **chờ hoàn tất các bài kiểm thử cuối cùng**, chưa tuyên bố hoàn thành tuyệt đối cho đến khi các bài test còn lại được chạy và xác nhận.

Các nội dung nên giữ trong danh sách kiểm thử cuối:

1. Chạy lặp lại nhiều chu kỳ khởi động → hoạt động → Exit để kiểm tra tính ổn định.
2. Kiểm tra tình huống server khởi động chậm hoặc health check thất bại, sau đó phục hồi.
3. Xác nhận trạng thái Tray chuyển đổi chính xác khi ứng dụng gặp lỗi và khi hoạt động trở lại.
4. Theo dõi CPU/RAM của launcher khi Odysseus chạy ổn định và khi để nhàn rỗi.
5. Xác nhận không còn tiến trình hoặc cổng server thuộc phiên Odysseus sau khi Exit; bảo đảm LM Studio vẫn hoạt động.
6. Kiểm tra Check version trong tình huống không có mạng hoặc GitHub không phản hồi để bảo đảm thông báo lỗi rõ ràng.

### 9.4. Kết luận cập nhật

Giai đoạn 2 đã chuyển từ trạng thái triển khai module riêng lẻ sang **tích hợp thực tế và vận hành được**. Những chức năng chính gồm khởi chạy, System Tray, trạng thái Running, Open, Check version, tự động mở trình duyệt và Exit đã được người dùng kiểm tra thành công.

Hiện chỉ còn các bài kiểm thử cuối về độ bền, tình huống lỗi/phục hồi và mức tiêu thụ tài nguyên. Sau khi hoàn tất các bài test này mới chốt trạng thái Giai đoạn 2 là hoàn thành.


---

## 10. Rà soát mã nguồn launcher và các điểm cần xử lý – 25/12/2026

Đã rà soát toàn bộ file `launch-windows.ps1` (679 dòng) được người dùng cung cấp. Đây là đánh giá trên launcher; việc đối chiếu đầy đủ hành vi giữa launcher và hai module `windows-process.psm1`, `windows-tray.psm1` vẫn cần thực hiện trước khi kết luận về toàn bộ hệ thống.

### 10.1. Các phần đã được xác nhận qua mã nguồn và kiểm thử trước đó

- Launcher nạp hai module quản lý tiến trình và System Tray.
- Server được khởi chạy qua `Start-OdysseusServer`, sử dụng `src.app_cli`.
- Health monitoring gọi endpoint nhẹ `/api/health`; chu kỳ timer được điều chỉnh theo trạng thái.
- Sau ba lần health check thất bại liên tiếp, trạng thái Tray được đặt thành Error.
- Khi health check thành công trở lại, bộ đếm lỗi được đặt về 0 và trạng thái Tray được cập nhật Running.
- Check version là thao tác thủ công, lấy commit local từ `/api/version` và đối chiếu với upstream branch `dev`; không tự tải hoặc cập nhật mã nguồn.
- Exit gọi `Stop-OdysseusServer` với thời gian chờ 90 giây. Nếu thao tác dừng thất bại, callback đặt lại cờ Stopping, giữ thông báo Error và cho phép người dùng thử Exit lại.

### 10.2. Vấn đề ưu tiên cao: cleanup có thể đóng Tray dù server chưa dừng

Trong khối `finally`, launcher gọi `Stop-OdysseusServer` khi Tray loop kết thúc bất thường. Tuy nhiên, kết quả trả về của lệnh này hiện không được kiểm tra. Sau đó, launcher vẫn đặt `$state.TrayDisposed = $true` và gọi `Stop-OdysseusTray`.

Vì vậy, nếu graceful shutdown thất bại hoặc hết thời gian chờ, Tray vẫn có thể bị giải phóng trong khi server còn chạy. Người dùng có thể mất giao diện quản lý và không còn cách thử Exit lại từ menu Tray.

**Hướng xử lý đã đề xuất:** điều chỉnh cleanup để chỉ giải phóng Tray sau khi xác nhận server đã dừng; nếu không dừng được, phải giữ lại khả năng quản lý hoặc thông báo lỗi rõ ràng. Không được tự động cưỡng chế kết thúc tiến trình.

### 10.3. Vấn đề cần cải thiện: kiểm tra trạng thái tiến trình trước HTTP health check

Trong callback `$onTick`, launcher hiện gọi `/api/health` mà chưa kiểm tra trực tiếp `$serverProcess.HasExited`.

Điều này khiến launcher chưa phân biệt rõ trường hợp tiến trình server đã thoát với trường hợp tiến trình còn chạy nhưng endpoint tạm thời không phản hồi.

**Hướng xử lý đã đề xuất:** kiểm tra trạng thái tiến trình trước khi gọi HTTP. Nếu tiến trình đã thoát, cập nhật Tray sang Error và ghi nhận tình trạng. Không tự động khởi động lại server trong phạm vi thay đổi này.

### 10.4. Các tinh chỉnh mức ưu tiên thấp hơn

1. Rà soát các dòng log chẩn đoán console sau khi cửa sổ đã bị ẩn. Có thể loại bỏ log tạm hoặc chuyển sang log file nếu thực sự cần lưu.
2. Giữ nguyên các bước cài đặt/kiểm tra dependencies trong startup ở thời điểm hiện tại vì đây là hành vi kế thừa từ launcher gốc. Chỉ tối ưu sau khi xác định rõ yêu cầu của từng bước, tránh làm thay đổi quy trình thiết lập môi trường.

### 10.5. Thứ tự xử lý thống nhất

1. Sửa lỗi cleanup có thể đóng Tray khi server chưa dừng.
2. Bổ sung kiểm tra trạng thái tiến trình trước HTTP health check.
3. Rà soát log console.
4. Kiểm thử các tình huống lỗi và phục hồi.
5. Đo CPU/RAM khi launcher ở trạng thái nhàn rỗi.

**Nguyên tắc giữ nguyên:** không thay đổi VBS nếu không cần thiết; không dừng hoặc can thiệp LM Studio; không kill toàn bộ tiến trình Python; không thay đổi logic AI/model/provider; không thêm cơ chế tự khởi động lại server khi chưa có yêu cầu và thiết kế an toàn riêng.

### 10.6. Trạng thái rà soát

- Đã hoàn tất đọc và rà soát file `launch-windows.ps1`.
- Đã xác định được rủi ro cleanup trong khối `finally` và khoảng trống kiểm tra trạng thái tiến trình.
- Chưa sửa mã nguồn trong repository Odysseus.
- Chưa thực hiện kiểm thử lỗi có chủ đích.
- Chưa đối chiếu lại phiên bản hiện tại của hai module `windows-process.psm1` và `windows-tray.psm1`.

Do đó, Giai đoạn 2 vẫn đang ở trạng thái **tích hợp hoạt động, tiếp tục hoàn thiện và kiểm thử độ bền**; chưa chốt hoàn thành.


---

## 11. Ý tưởng mở rộng Check version thành Check update – để sau Giai đoạn 2

Người dùng đề xuất mở rộng chức năng kiểm tra phiên bản hiện tại. Hiện tại, mục **Check version** chỉ đối chiếu phiên bản/commit local với upstream để thông báo tình trạng cập nhật; chưa thực hiện thao tác tích hợp mã nguồn mới vào bản local.

**Định hướng tính năng trong tương lai:**

1. Người dùng chọn **Check version** trong System Tray.
2. Odysseus kiểm tra commit local và commit mới nhất trên upstream branch `dev`.
3. Nếu không có phiên bản mới, thông báo rằng bản local đã cập nhật.
4. Nếu phát hiện upstream có commit mới, hiển thị thông tin cập nhật và hỏi người dùng có muốn thực hiện merge hay không.
5. Chỉ khi người dùng xác nhận rõ ràng mới tiến hành quy trình cập nhật/merge. Nếu người dùng từ chối, giữ nguyên mã nguồn local.

**Các nguyên tắc an toàn cần thiết khi thiết kế:**

- Không tự động merge ngay sau khi kiểm tra.
- Trước khi merge phải kiểm tra trạng thái Git working tree; không ghi đè hoặc làm mất thay đổi chưa commit của người dùng.
- Phải phân biệt trường hợp local có thể fast-forward, local và upstream đã phân kỳ, hoặc có xung đột. Không mặc định mọi trường hợp đều merge an toàn.
- Nếu phát sinh xung đột hoặc trạng thái không an toàn, dừng quy trình và thông báo rõ; không tự ý reset, discard hoặc force checkout.
- Việc cập nhật phải nhắm đúng repository và branch đã cấu hình; không ảnh hưởng LM Studio hay dữ liệu/cấu hình riêng của người dùng.
- Cần có bước xác nhận trước hành động làm thay đổi mã nguồn local và thông báo kết quả sau khi hoàn tất.

**Phạm vi thời gian:** Đây là ý tưởng mở rộng được ghi nhận cho giai đoạn sau. Không triển khai trong phần công việc hiện tại. Tiếp tục hoàn thiện và kiểm thử các hạng mục thuộc **Giai đoạn 2** trước; sau khi Giai đoạn 2 được chốt mới đưa tính năng hỏi xác nhận merge vào kế hoạch thực hiện.

