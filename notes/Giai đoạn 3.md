# Giai đoạn 3 – Hoàn thiện launcher Windows và cập nhật upstream

> **Trạng thái:** Đã triển khai và kiểm thử các chức năng launcher cơ bản; đang xử lý các tình huống vòng đời tiến trình bất thường (Mutex recovery và server mồ côi).
> **Mục tiêu:** Giữ launcher upstream nguyên bản, dùng launcher Windows riêng cho System Tray và cập nhật Odysseus theo quy trình thử nghiệm – xác minh – fast-forward an toàn.

## 1. Mục tiêu và kiến trúc đích

Giai đoạn này nhằm hoàn thiện launcher Windows và tách phần tích hợp Windows khỏi launcher upstream để giảm xung đột khi cập nhật.

Cấu trúc runtime mục tiêu:

- `launch-windows.ps1`: giữ nguyên file upstream, không chỉnh sửa trực tiếp.
- `odysseus-tray.ps1`: launcher Windows riêng, được gọi bởi `Odysseus.vbs`; điều phối System Tray và server, chứa phần setup cần thiết được port có chọn lọc từ upstream.
- `scripts/windows-process.psm1`: quản lý tiến trình server và graceful shutdown.
- `scripts/windows-tray.psm1`: quản lý System Tray và menu.

Không tạo `windows-integration.psm1` ngay từ đầu. Chỉ cân nhắc tách module ở Bước D nếu launcher riêng thực sự khó bảo trì.

Repo companion lưu file trong thư mục `windows/`, nhưng đây chỉ là cấu trúc lưu trữ. Khi chạy, các file phải được đặt đúng runtime layout bên trong thư mục Odysseus. VBS trong bản thử nghiệm phải trỏ đến launcher của chính bản sao, không được trỏ nhầm về thư mục cài đặt chính.

## 2. Theo dõi nguồn gốc launcher riêng

Mỗi phiên bản `odysseus-tray.ps1` phải ghi rõ SHA commit upstream chính xác dùng làm cơ sở, không chỉ ghi branch `dev`.

Khi upstream cập nhật, đối chiếu launcher upstream giữa hai mốc:

```powershell
git diff <commit-cu> <commit-moi> -- launch-windows.ps1
```

Đánh giá thủ công thay đổi liên quan đến Python, virtual environment, dependency, setup, CUDA và lệnh chạy server. Chỉ port phần cần thiết sang launcher riêng; không chép mù toàn bộ launcher upstream.

## 3. Bước A – Kiểm tra Git và sửa lỗi launcher hiện tại

**Mục tiêu:** Xác định chính xác trạng thái repository trước khi sửa, sau đó xử lý các lỗi ổn định đã được review.

### A1. Kiểm tra trạng thái trước khi thay đổi

Người dùng cung cấp kết quả các lệnh tại thư mục repository chính:

```powershell
git status --short --branch
git log --oneline --decorate -10
git log --oneline origin/dev..HEAD
git log --oneline HEAD..origin/dev
git diff -- launch-windows.ps1
git diff --cached -- launch-windows.ps1
git remote -v
```

Nếu remote tracking branch không phải `origin/dev`, xác định đúng upstream branch trước khi diễn giải.

Phân loại rõ:
- Thay đổi chưa stage trong working tree.
- Thay đổi đã stage.
- Thay đổi đã nằm trong commit local.
- Commit local chưa có ở upstream và commit upstream chưa có ở local.
- File untracked có nguy cơ bị ảnh hưởng khi cập nhật.

Không dùng `git restore`, `reset`, `stash`, rebase, cherry-pick hoặc merge trước khi hiểu rõ trạng thái và trao đổi với người dùng. Nếu thay đổi trong `launch-windows.ps1` đã được commit, không coi `git restore` là cách khôi phục phù hợp; phải xác định commit và nội dung cần giữ.

### A2. Sửa lỗi theo thứ tự

Sau khi trạng thái Git được làm rõ và có điểm khôi phục phù hợp:

- [ ] Bổ sung log tối thiểu ngay từ bước này để ghi nhận lỗi trong quá trình sửa.
- [ ] Thêm Mutex chống khởi chạy nhiều launcher cùng lúc.
- [ ] Khi phát hiện launcher/server đã hoạt động, kiểm tra trạng thái trước khi mở trình duyệt; không tạo thêm server hoặc Tray.
- [ ] Giải phóng Mutex đúng cách khi launcher thoát, kể cả khi phát sinh lỗi.
- [ ] Xử lý commit trả về `unknown` như trạng thái không xác định, không coi đó là commit hợp lệ để so sánh.
- [ ] Bổ sung `catch` để ghi log và thông báo lỗi; bảo đảm cleanup vẫn được thực hiện.
- [ ] Kiểm thử khởi chạy bình thường, mở launcher lần hai, server đã chạy, lỗi khởi động và thoát ứng dụng.

Không chuyển closure như `$onTick` sang module khác trong bước này. Bảo toàn các hành vi đã kiểm thử ở Giai đoạn 2: `CTRL_BREAK_EVENT`, graceful shutdown, không tự khởi động lại và không ảnh hưởng LM Studio.

## 4. Bước B – Cập nhật và kiểm thử trên bản sao độc lập

**Mục tiêu:** Xác minh upstream mới và launcher riêng trước khi thay đổi thư mục cài đặt chính.

### B1. Chuẩn bị bản sao và điểm khôi phục

- [ ] Ghi nhận commit hiện tại, branch, remote và trạng thái working tree.
- [ ] Sao lưu `.env` và `data/`; không đưa dữ liệu hoặc bí mật vào Git.
- [ ] Ghi lại SHA commit hiện tại để có thể quay lại mã nguồn cũ.
- [ ] Giữ nguyên venv hiện tại làm phương án khôi phục; không xóa venv cũ trong lúc thử nghiệm.
- [ ] Tạo bản sao thư mục cài đặt để thử nghiệm độc lập.
- [ ] Không sao chép/dùng chung venv cũ; tạo venv mới trong bản sao.
- [ ] Không dùng chung thư mục dữ liệu giữa bản chính và bản thử nghiệm.
- [ ] Sửa VBS trong bản sao để gọi đúng `odysseus-tray.ps1` nằm trong bản sao.
- [ ] Tắt ứng dụng ở thư mục chính trước khi chạy bản sao vì hai bản có thể cùng dùng cổng 7000 và cùng tên Mutex. Không chạy đồng thời nếu chưa cô lập và kiểm thử riêng cổng, Mutex và dữ liệu.

### B2. Cập nhật mã nguồn trong bản sao

- [ ] Fetch đúng upstream remote và branch `dev`; xác định SHA commit cụ thể sẽ thử.
- [ ] Cập nhật mã nguồn bản sao theo fast-forward an toàn; không force, hard reset hoặc discard thay đổi.
- [ ] So sánh `launch-windows.ps1` giữa SHA upstream làm cơ sở trước đó và SHA mới bằng lệnh ở Mục 2.
- [ ] Đọc kỹ thay đổi setup Python, venv, dependency, requirements, CUDA và entry point chạy server.
- [ ] Tạo/cập nhật `odysseus-tray.ps1` từ logic upstream mới và phần tích hợp Windows đã kiểm chứng.
- [ ] Ghi SHA upstream mới làm cơ sở của launcher riêng.

### B3. Port Ensure-AppVenv đúng thời điểm

Không port `Ensure-AppVenv` trước khi bản sao có đầy đủ các file upstream mà hàm này phụ thuộc.

Logic được review có liên quan đến `scripts/check_no_orjson.py`, requirements bootstrap và các file requirements tương ứng. Thiếu script hoặc dùng sai phiên bản có thể khiến dependency guard báo lỗi sai nguyên nhân.

- [ ] Chỉ tích hợp `Ensure-AppVenv` sau khi các script và requirements cần thiết đã có trong bản sao.
- [ ] Phân biệt mã thoát báo package bị cấm với lỗi script không tồn tại hoặc thực thi thất bại.
- [ ] Giữ cơ chế backup/restore venv và bảo toàn `.env`, `data/`, `logs/` theo logic upstream đã xác minh.
- [ ] Kiểm thử venv mới, venv hợp lệ và venv cần tạo lại.
- [ ] Nếu cài đặt thất bại, không xóa venv cũ hoặc dữ liệu người dùng.

### B4. Kiểm thử và xác định phạm vi đạt

- [ ] PowerShell Parser và kiểm tra cú pháp.
- [ ] Tạo/kiểm tra venv và dependency.
- [ ] Khởi chạy server và health endpoint.
- [ ] System Tray, Open và Check version.
- [ ] Graceful shutdown và giải phóng cổng.
- [ ] Không dừng hoặc can thiệp LM Studio.
- [ ] Không mất `.env`, dữ liệu hoặc file tùy chỉnh.
- [ ] Kiểm tra chức năng phụ thuộc ChromaDB nếu dịch vụ ChromaDB được cấu hình và chạy trong môi trường thử nghiệm.

**Lưu ý ChromaDB:** Chưa có quyết định cuối cùng về việc triển khai ChromaDB standalone trên Windows. Nếu dịch vụ chưa được cài đặt/cấu hình hoặc không chạy, phải ghi rõ các chức năng phụ thuộc ChromaDB là *chưa được kiểm chứng*. Không gọi kết quả là full pass khi các chức năng này chưa được thử.

### B5. Chốt SHA được phép merge

Chỉ sau khi bản sao vượt qua các kiểm tra phù hợp:

- [ ] Ghi lại chính xác SHA upstream đã thử nghiệm.
- [ ] Ghi kết quả kiểm thử, phần chưa kiểm thử và lý do.
- [ ] Xác nhận bản sao dùng đúng launcher riêng và VBS không trỏ về thư mục chính.

Không merge một `origin/dev` mới hơn SHA đã thử. Nếu upstream tiến thêm commit trong lúc kiểm thử, phải đánh giá diff và thử nghiệm lại commit mới trước khi cập nhật repository chính.

## 5. Bước C – Cập nhật repository chính và chuẩn bị rollback

**Mục tiêu:** Chỉ đưa đúng phiên bản đã thử nghiệm vào thư mục chính, với phương án khôi phục rõ ràng.

### C1. Điều kiện trước khi merge

- [ ] Kiểm tra lại trạng thái repository chính, branch, remote, working tree và commit local.
- [ ] Xác nhận không có thay đổi local hoặc file untracked sẽ bị ghi đè/mất.
- [ ] Sao lưu `.env` và `data/`; ghi lại SHA commit cũ.
- [ ] Giữ venv cũ cho đến khi phiên bản mới hoạt động ổn định.
- [ ] Đánh giá upstream mới có migration hoặc thay đổi định dạng dữ liệu không.

Nếu có thay đổi local chưa commit, commit phân kỳ, conflict hoặc file untracked có nguy cơ trùng đường dẫn, dừng để xử lý sau khi trao đổi. Không tự stash, reset, rebase hoặc ghi đè.

### C2. Merge đúng phiên bản đã thử

- [ ] Chỉ fast-forward tới **SHA đã kiểm thử ở Bước B**, ví dụ `git merge --ff-only <TESTED_SHA>`.
- [ ] Không dùng `git merge origin/dev` nếu branch đã tiến xa hơn SHA được thử.
- [ ] Giữ nguyên `launch-windows.ps1` upstream; không đưa phần tùy chỉnh Windows trở lại file này.
- [ ] Đặt/cập nhật `odysseus-tray.ps1` và các module theo runtime layout.
- [ ] Cập nhật VBS để gọi launcher riêng.
- [ ] Kiểm thử lại trên thư mục cài đặt chính.

### C3. Quy trình rollback

Nếu bản mới không hoạt động:

1. Dừng ứng dụng theo cách graceful nếu có thể.
2. Ghi lại lỗi và trạng thái; không tiếp tục các thao tác ghi dữ liệu không cần thiết.
3. Khôi phục mã nguồn về SHA cũ theo phương án Git đã xác định trước.
4. Khôi phục venv cũ nếu venv mới không tương thích.
5. Chỉ khôi phục `.env` hoặc `data/` từ backup khi cần và sau khi đánh giá thay đổi dữ liệu.
6. Kiểm tra lại khả năng khởi chạy và dữ liệu.

**Quan trọng:** Quay mã nguồn về commit cũ chưa chắc đủ nếu bản mới đã thực hiện migration hoặc ghi dữ liệu theo định dạng mới. Phải xác định ảnh hưởng đến dữ liệu trước khi rollback; không ghi đè database/dữ liệu bằng backup một cách máy móc.

## 6. Bước D – Cải thiện trải nghiệm và đánh giá tái cấu trúc

Chỉ thực hiện sau khi kiến trúc launcher riêng và cập nhật upstream đã ổn định.

### D1. Log, trạng thái và Tray

- [ ] Hoàn thiện log file để chẩn đoán khi console bị ẩn.
- [ ] Cải thiện trạng thái `Starting`, `Running`, `Error`; tránh báo Error quá sớm khi server còn khởi động.
- [ ] Không để Check version gọi mạng đồng bộ làm treo message loop.
- [ ] Không để Exit khóa giao diện trong thời gian chờ server tắt.
- [ ] Xử lý chênh lệch thời gian chờ shutdown của launcher (90 giây) và khả năng server cần tối đa 900 giây.
- [ ] Thiết kế chờ shutdown không khóa giao diện, có trạng thái theo dõi.
- [ ] Tiếp tục ưu tiên graceful shutdown bằng `CTRL_BREAK_EVENT`; không force kill như hành vi mặc định.

### D2. Đánh giá tách module

- [ ] Đánh giá độ dài và độ phức tạp thực tế của `odysseus-tray.ps1`.
- [ ] Chỉ tạo `windows-integration.psm1` nếu thực sự cải thiện khả năng bảo trì.
- [ ] Nếu tách module, xác định rõ biến, tham số, callback và phạm vi closure; kiểm thử lại toàn bộ luồng bị ảnh hưởng.
- [ ] Không tái cấu trúc chỉ để có cấu trúc module đẹp hơn.

## 7. Nguyên tắc an toàn xuyên suốt

1. Giữ launcher upstream nguyên bản; tích hợp Windows nằm trong launcher riêng.
2. Không tự động merge khi chỉ kiểm tra phiên bản; mọi cập nhật cần xác nhận rõ ràng của người dùng.
3. Thử nghiệm trên bản sao trước khi cập nhật thư mục chính.
4. Chỉ fast-forward tới SHA đã thử nghiệm; không force, hard reset, tự động stash hoặc tự giải quyết conflict.
5. Bảo toàn `.env`, `data/`, `logs/` và file tùy chỉnh.
6. Không dùng chung venv hoặc dữ liệu giữa bản chính và bản thử nghiệm.
7. Không chạy đồng thời hai bản trên cùng cổng/Mutex nếu chưa cô lập và kiểm thử.
8. Giữ graceful shutdown; không force kill server và không tự khởi động lại.
9. Không can thiệp LM Studio.
10. Không thay đổi logic AI, model, provider hoặc cấu hình phục vụ model trong phạm vi này.

## 8. Tiêu chí hoàn thành

- Trạng thái Git và thay đổi local được phân loại rõ trước khi sửa.
- Launcher riêng xử lý đúng Mutex, commit `unknown`, lỗi và log tối thiểu.
- `launch-windows.ps1` được giữ nguyên upstream; VBS gọi `odysseus-tray.ps1`.
- Có SHA upstream làm cơ sở cho launcher riêng và quy trình so sánh diff.
- Bản sao độc lập dùng venv mới, VBS trỏ đúng launcher và không dùng chung dữ liệu với bản chính.
- `Ensure-AppVenv` chỉ được port khi đủ file phụ thuộc và đã kiểm thử.
- SHA được merge chính là SHA đã thử nghiệm; không merge commit upstream mới hơn chưa kiểm chứng.
- Có backup và rollback plan xét cả mã nguồn, venv, `.env`, dữ liệu và migration.
- Phạm vi kiểm thử ChromaDB được ghi trung thực; phần chưa kiểm thử không được coi là full pass.
- Tray, Open, Check version, graceful shutdown tiếp tục hoạt động và không ảnh hưởng LM Studio.

## 9. Trạng thái triển khai thực tế (cập nhật 27/12/2026)

### 9.1. Những chức năng đã triển khai và được người dùng xác nhận

- [x] Launcher Windows có thể khởi chạy Odysseus và Uvicorn.
- [x] System Tray xuất hiện và có các mục Status, Open, Check version, Exit.
- [x] Open hoạt động; Check version hiển thị commit local và commit dev mới nhất.
- [x] Exit đã hoạt động trong trường hợp launcher hiện tại sở hữu tiến trình server.
- [x] Đã xử lý trường hợp mở launcher lần hai để không tạo thêm phiên launcher/tab trình duyệt.
- [x] Đã kiểm tra trường hợp Exit thông thường: tiến trình liên quan kết thúc và System Tray biến mất.

Các xác nhận trên chỉ áp dụng cho những tình huống đã được người dùng chạy thử. Không suy rộng thành bảo đảm cho mọi trường hợp crash hoặc tiến trình mồ côi.

### 9.2. Vấn đề đang mở

**Mutex recovery**

- Bài kiểm thử Mutex gần nhất do người dùng chạy thất bại tại bước xác nhận phục hồi quyền sở hữu, với thông báo: `AbandonedMutexException was not observed.`
- Output người dùng gửi vẫn hiển thị nhãn bước của phiên bản test cũ, khác với nội dung test mới đã được đề xuất cập nhật. Vì vậy cần xác định chính xác file test và module nào đang có trên máy trước khi kết luận nguyên nhân.
- Chưa xác nhận Mutex recovery hoạt động đúng trên Windows.

**Server mồ côi và chế độ attached**

- Cần phân biệt rõ launcher đang sở hữu server do chính nó khởi chạy với launcher chỉ kết nối vào server đã tồn tại.
- Khi PowerShell launcher bị đóng/crash nhưng Uvicorn còn chạy, launcher mới có thể phát hiện PID đang lắng nghe trên cổng 7000 và chuyển sang trạng thái attached.
- Chưa xác minh Exit có thể dừng server trong trạng thái attached. `CTRL_BREAK_EVENT` có thể không tới được tiến trình mồ côi vì tiến trình đó có thể thuộc console/process group cũ.
- Hướng xử lý tạm thời an toàn: trong trạng thái attached, Open vẫn dùng được; Exit chỉ đóng Tray và phải thông báo rõ server vẫn còn chạy nếu chưa có cơ chế shutdown được xác minh. Không được báo đã dừng server khi chỉ mới đóng Tray.

### 9.3. Các hạng mục chưa hoàn tất

- [ ] Kiểm thử luồng launcher crash → mở launcher mới → attached → Exit.
- [ ] Chốt cách shutdown server mồ côi an toàn, không force-kill và không ảnh hưởng LM Studio.
- [ ] Xác minh và hoàn thiện Mutex recovery sau khi đối chiếu đúng phiên bản test/module đang chạy.
- [ ] Xử lý commit hiển thị `unknown`.
- [ ] Bổ sung/hoàn thiện `catch` và logging.
- [ ] Rà soát các bước health check bị lặp sau khi luồng sở hữu/attached đã rõ ràng.

### 9.4. Bước tiếp theo

Ưu tiên trước mắt là thiết kế và kiểm thử rõ hai chế độ:

1. **Launcher-owned:** launcher sở hữu tiến trình server; Exit thực hiện graceful shutdown như luồng đã kiểm thử.
2. **Attached:** launcher chỉ kết nối tới server có sẵn; không giả định có quyền gửi Ctrl+Break tới tiến trình đó. Nếu chưa có cách shutdown an toàn đã kiểm thử, Exit phải thông báo server vẫn chạy.

Sau khi giải quyết và kiểm thử hai chế độ này, quay lại xác minh Mutex recovery. Không mở rộng tính năng mới trong lúc các vấn đề vòng đời tiến trình còn chưa rõ.

