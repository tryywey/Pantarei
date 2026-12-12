# Thông báo bảo mật Pantarei 0.5.1

Hotfix bảo mật đã được phát hành để ngừng phân phối khóa xác thực KubeJS dùng chung. Nội dung modpack và phiên bản loader không thay đổi. Khóa cũ phải được coi là đã lộ.

1. Thoát hoàn toàn Minecraft.
2. Cập nhật hotfix nhưng **chưa khởi chạy game**. Dùng updater riêng; với Prism, không bấm Play để cập nhật vì game có thể tự chạy sau đó. Hãy dùng cách cập nhật riêng bằng bootstrap trong hướng dẫn đi kèm.
3. Sau khi cập nhật thành công, làm theo hướng dẫn tạo khóa ngẫu nhiên mới **trên chính máy của bạn**. Giữ `enabled=true` và `public_address` là chuỗi rỗng. Không tắt web server, không dùng khóa trống hoặc khóa được chia sẻ.
4. Chỉ chơi sau khi đã đổi khóa. Không khôi phục file cấu hình từ bản pack cũ. Không gửi file `web_server.json`, token hoặc đường dẫn explorer chứa token cho người khác.

Việc xóa file khỏi bản hiện tại không xóa khóa cũ khỏi lịch sử Git hay các bản đã tải. Hướng dẫn cập nhật riêng và đổi khóa: [TASK-015A-H-REPORT.md](TASK-015A-H-REPORT.md), mục “Local rotation procedure”. Thông báo này là bản nháp để chủ pack cung cấp kèm hướng dẫn; chưa được gửi ra ngoài.
