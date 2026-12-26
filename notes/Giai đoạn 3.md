# Giai đoạn 3 – Hoàn thiện launcher Windows và tích hợp cập nhật upstream

> **Trạng thái:** Đã thống nhất kế hoạch; chưa bắt đầu triển khai.
> **Repository:** Tài liệu tiến độ và mã tùy chỉnh của người dùng. Đây không phải bản fork của Odysseus.
> **Mục tiêu:** Giữ launcher upstream nguyên bản, duy trì launcher Windows riêng và xây dựng quy trình cập nhật upstream an toàn, có kiểm thử trước khi áp dụng vào thư mục cài đặt chính.

## 1. Mục tiêu

Giai đoạn 3 có hai mục tiêu liên quan:

1. Hoàn thiện độ ổn định của launcher Windows hiện tại mà không tái cấu trúc không cần thiết.
2. Tách phần khởi chạy/tích hợp Windows khỏi file launcher được upstream theo dõi, từ đó giảm xung đột khi cập nhật mã nguồn Odysseus từ nhánh `dev`.

Sau khi hoàn thành, người dùng vẫn chủ động kiểm tra phiên bản và xác nhận trước khi cập nhật. Không tự động merge chỉ vì phát hiện upstream có commit mới.

## 2. Kiến trúc mục tiêu

Dự kiến chuyển sang cấu trúc:

- `launch-windows.ps1`: giữ nguyên bản upstream, không chỉnh sửa trực tiếp.
- `odysseus-tray.ps1`: launcher Windows riêng, được gọi bởi `Odysseus.vbs`; chứa phần setup cần thiết và điều phối server cùng System Tray.
- `scripts/windows-process.psm1`: tiếp tục quản lý tiến trình server và graceful shutdown.
- `scripts/windows-tray.psm1`: tiếp tục quản lý biểu tượng System Tray và menu.

Không tạo `windows-integration.psm1` ngay từ đầu. Chỉ cân nhắc tách module điều phối nếu sau khi triển khai, `odysseus-tray.ps1` thực sự khó bảo trì.

### 2.1. Theo dõi nguồn gốc launcher riêng

Khi tạo `odysseus-tray.ps1`, phải ghi rõ commit upstream chính xác đã dùng làm cơ sở sao chép logic setup. Không chỉ ghi tên branch `dev`, vì branch tiếp tục thay đổi.

Mỗi lần cập nhật cần đối chiếu phiên bản launcher upstream cũ và mới, ví dụ:

```powershell
git diff <commit-cu> <commit-moi> -- launch-windows.ps1
```

Sau đó đánh giá thủ công những thay đổi liên quan đến Python, virtual environment, dependency, setup, CUDA và cách khởi chạy server để port phần cần thiết sang launcher riêng. Không chép mù toàn bộ launcher upstream vào file tùy chỉnh.

## 3. Giai đoạn 1 – Sửa lỗi trên launcher hiện tại

**Mục tiêu:** Sửa các lỗi đã thống nhất trước khi thay đổi kiến trúc.

Các công việc:

- [ ] Thêm Mutex chống khởi chạy nhiều launcher cùng lúc.
- [ ] Khi phát hiện một launcher/server đã hoạt động, kiểm tra trạng thái đó trước khi mở trình duyệt; không mở thêm server hoặc tạo thêm Tray.
- [ ] Giải phóng Mutex đúng cách khi launcher thoát, kể cả khi có lỗi.
- [ ] Xử lý giá trị commit `"unknown"` như trạng thái không xác định, không coi đó là một commit hợp lệ để so sánh.
- [ ] Bổ sung `catch` để ghi nhận và thông báo lỗi phù hợp; bảo đảm cleanup hiện có vẫn được thực hiện.
- [ ] Kiểm thử các tình huống khởi chạy bình thường, mở launcher lần hai, server đã chạy, lỗi khởi động và thoát ứng dụng.

**Ràng buộc:** Chỉ sửa tối thiểu trên launcher hiện tại. Không chuyển closure như `$onTick` sang module khác trong bước này. Bảo toàn các hành vi đã kiểm thử ở Giai đoạn 2, đặc biệt là `CTRL_BREAK_EVENT`, graceful shutdown, không tự khởi động lại và không ảnh hưởng LM Studio.

## 4. Giai đoạn 2 – Thử nghiệm cập nhật upstream trên bản sao và merge

**Mục tiêu:** Xác minh việc cập nhật mã nguồn và chuyển sang launcher riêng mà không làm hỏng môi trường đang sử dụng.

### 4.1. Chuẩn bị an toàn

- [ ] Ghi nhận commit hiện tại, branch, remote và trạng thái working tree.
- [ ] Sao lưu `.env` và thư mục `data/`; không đưa dữ liệu hoặc bí mật vào Git.
- [ ] Tạo bản sao thư mục cài đặt Odysseus để thử nghiệm độc lập.
- [ ] Tạo virtual environment mới trong bản sao; không dùng chung venv của thư mục chính.
- [ ] Xác minh các file cần thiết và dung lượng lưu trữ trước khi tiếp tục.

Không thực hiện thao tác cập nhật trực tiếp trên thư mục cài đặt chính trong giai đoạn thử nghiệm.

### 4.2. Cập nhật trên bản sao

- [ ] Fetch và xác minh commit mới nhất của đúng upstream remote và branch `dev`.
- [ ] Cập nhật mã nguồn trên bản sao theo quy trình fast-forward an toàn; không force, reset hard hoặc discard thay đổi.
- [ ] Đọc diff giữa commit upstream làm cơ sở trước đó và commit mới, tập trung vào `launch-windows.ps1`, setup Python, venv, dependency và lệnh khởi chạy server.
- [ ] Tạo `odysseus-tray.ps1` từ logic launcher upstream mới, đồng thời giữ phần tích hợp Windows riêng.
- [ ] Ghi lại commit upstream dùng làm cơ sở của `odysseus-tray.ps1`.

### 4.3. Tích hợp Ensure-AppVenv đúng thời điểm

Không port `Ensure-AppVenv` như một bước độc lập trước khi cập nhật mã upstream.

Hàm này phụ thuộc vào các thành phần đi kèm, trong đó có `scripts/check_no_orjson.py` và các file requirements/bootstrap tương ứng. Nếu script guard chưa tồn tại hoặc không tương thích, launcher có thể dừng với lỗi dependency guard.

Vì vậy:

- [ ] Chỉ tích hợp `Ensure-AppVenv` sau khi bản sao đã có đầy đủ script và requirements tương ứng từ upstream.
- [ ] Kiểm tra rõ mã thoát của dependency guard; phân biệt trường hợp package bị cấm với trường hợp script không tồn tại hoặc thực thi thất bại.
- [ ] Giữ cơ chế backup/restore venv và bảo toàn `.env`, `data/`, `logs/` theo logic upstream đã xác minh.
- [ ] Kiểm thử trường hợp venv mới, venv hợp lệ và venv cần tạo lại.
- [ ] Không xóa venv cũ hoặc dữ liệu người dùng nếu quá trình tạo/cài venv mới thất bại.

### 4.4. Kiểm thử bản sao

Chỉ xem xét merge khi bản sao vượt qua các kiểm tra phù hợp:

- [ ] PowerShell Parser và các kiểm tra cú pháp liên quan.
- [ ] Setup/kiểm tra virtual environment và dependency.
- [ ] Khởi chạy server và health endpoint.
- [ ] System Tray, Open và Check version.
- [ ] Graceful shutdown và giải phóng cổng.
- [ ] Không dừng hoặc can thiệp LM Studio.
- [ ] Không làm mất `.env`, `data/` hoặc file tùy chỉnh.

### 4.5. Merge vào repository chính

Sau khi thử nghiệm đạt yêu cầu:

- [ ] Kiểm tra lại trạng thái repository chính, branch `dev`, remote và commit local.
- [ ] Xác nhận cập nhật có thể thực hiện bằng fast-forward only.
- [ ] Nếu có thay đổi local chưa commit, commit phân kỳ, conflict hoặc file untracked có nguy cơ trùng đường dẫn, dừng và xử lý riêng sau khi trao đổi; không tự stash, reset, rebase hoặc ghi đè.
- [ ] Thực hiện fast-forward merge `origin/dev` vào repository chính.
- [ ] Đồng bộ `odysseus-tray.ps1` theo các thay đổi upstream đã được kiểm chứng.
- [ ] Kiểm thử lại trên thư mục cài đặt chính sau khi cập nhật.

**Điều kiện bắt buộc:** Không merge chỉ vì fetch thấy có commit mới. Chỉ merge sau khi bản sao thử nghiệm đã xác nhận tương thích. Nếu thử nghiệm thất bại, repository và môi trường chính phải giữ nguyên.

## 5. Giai đoạn 3 – Cải thiện log, trạng thái và Tray

**Mục tiêu:** Tăng khả năng quan sát và giữ giao diện phản hồi trong lúc server khởi động hoặc tắt.

- [ ] Ghi log launcher ra file để hỗ trợ chẩn đoán khi cửa sổ console bị ẩn.
- [ ] Cải thiện trạng thái `Starting`, `Running` và `Error`; tránh báo Error quá sớm khi server vẫn đang khởi động.
- [ ] Tránh để thao tác Check version gọi mạng đồng bộ làm treo message loop của Tray.
- [ ] Tránh để thao tác Exit chặn giao diện trong suốt thời gian chờ server tắt.
- [ ] Điều chỉnh thời gian chờ shutdown: launcher hiện chờ 90 giây trong khi server có thể cho phép shutdown tối đa 900 giây.
- [ ] Thiết kế việc chờ shutdown theo cách không khóa giao diện; hiển thị trạng thái và cho phép theo dõi tiến trình.
- [ ] Tiếp tục ưu tiên graceful shutdown bằng `CTRL_BREAK_EVENT`; không chuyển sang force kill như cách xử lý mặc định.

## 6. Giai đoạn 4 – Đánh giá tái cấu trúc

Sau khi các giai đoạn trên ổn định:

- [ ] Đánh giá độ dài và mức độ phức tạp của `odysseus-tray.ps1`.
- [ ] Chỉ tạo `windows-integration.psm1` nếu việc tách thực sự giúp bảo trì dễ hơn.
- [ ] Nếu tách module, xác định rõ biến, tham số, callback và phạm vi closure; kiểm thử lại các luồng bị ảnh hưởng.
- [ ] Không tái cấu trúc chỉ để đạt một cấu trúc module đẹp hơn.

## 7. Các nguyên tắc an toàn xuyên suốt

1. Giữ `launch-windows.ps1` nguyên bản upstream; không chỉnh sửa trực tiếp file này trong kiến trúc mục tiêu.
2. `Odysseus.vbs` gọi launcher riêng `odysseus-tray.ps1`.
3. Không tự động merge khi chỉ kiểm tra phiên bản; mọi cập nhật cần xác nhận rõ ràng của người dùng.
4. Chỉ cập nhật repository chính sau khi thử nghiệm trên bản sao thành công.
5. Chỉ dùng fast-forward khi trạng thái Git an toàn; không force, hard reset, tự động stash hoặc tự giải quyết conflict.
6. Bảo toàn `.env`, `data/`, `logs/` và các file tùy chỉnh.
7. Giữ nguyên hành vi graceful shutdown bằng `CTRL_BREAK_EVENT`; không force kill server.
8. Không tự khởi động lại server sau cập nhật nếu chưa có thiết kế và xác nhận riêng.
9. Không can thiệp LM Studio.
10. Không thay đổi logic AI, model, provider hoặc cấu hình phục vụ model trong phạm vi giai đoạn này.

## 8. Tiêu chí hoàn thành Giai đoạn 3

- Launcher hiện tại đã xử lý đúng Mutex, commit `unknown` và lỗi phát sinh.
- Launcher upstream được giữ nguyên; launcher Windows riêng hoạt động qua `Odysseus.vbs`.
- Có ghi nhận commit upstream làm cơ sở cho launcher riêng và quy trình đối chiếu diff giữa các phiên bản.
- Việc cập nhật đã được thử nghiệm trên bản sao với venv mới trước khi merge vào repository chính.
- Quy trình merge chỉ fast-forward khi an toàn và có sự xác nhận của người dùng.
- Log, trạng thái và Tray không bị khóa trong các thao tác mạng hoặc shutdown kéo dài.
- Các chức năng đã hoàn thành ở Giai đoạn 2 tiếp tục hoạt động.
- Không mất dữ liệu local và không ảnh hưởng LM Studio.

## 9. Trạng thái và bước tiếp theo

**Kế hoạch đã được người dùng thống nhất; chưa có hạng mục nào của kế hoạch mới được triển khai.**

Bước tiếp theo: bắt đầu Giai đoạn 1, kiểm tra phiên bản launcher hiện tại và sửa lần lượt Mutex, xử lý commit `unknown`, rồi bổ sung `catch`. Sau mỗi thay đổi cần kiểm tra cú pháp và kiểm thử trước khi chuyển sang mục tiếp theo.
