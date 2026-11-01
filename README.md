# Ubuntu System Configuration & Dotfiles Backup

Repository lưu trữ cấu hình môi trường, danh sách phần mềm và thiết lập giao diện cá nhân trên Ubuntu. Được thiết kế với tính năng tự động đóng gói (**backup**) và tự động khôi phục (**restore**) khi cài lại máy hoặc chuyển sang máy tính mới.

---

## 📁 Cấu trúc thư mục

```text
config_ubuntu/
├── .gitignore               # Bộ lọc chặn rò rỉ secret, key, token, history
├── README.md                # Tài liệu hướng dẫn sử dụng
├── backup.sh                # Script tự động thu thập cấu hình từ máy hiện tại
├── install.sh               # Script tự động cài đặt & khôi phục trên máy mới
├── packages/                # Danh sách phần mềm APT, Snap, Flatpak
│   ├── apt_manual_packages.txt
│   ├── dpkg_selections.txt
│   ├── apt-sources/         # Repo APT bên thứ ba (Chrome, VS Code, Docker, Cursor, PPA...)
│   ├── apt-keyrings/        # Khoá ký công khai của các repo trên
│   ├── manual_debs.txt      # Ứng dụng cài từ file .deb tải tay (phải tải lại thủ công)
│   ├── snap_packages.txt    # snap list đầy đủ (tham khảo)
│   ├── snap_apps.txt        # Snap apps để cài lại: tên, channel, classic
│   ├── flatpak_packages.txt # Flatpak apps: app id, remote
│   └── appimages.txt        # AppImage (phải tải lại thủ công)
├── shell/                   # Cấu hình Shell & Terminal
│   ├── .bashrc
│   ├── .profile
│   ├── .bash_aliases
│   ├── .gitconfig (an toàn, không chứa credentials)
│   └── starship.toml (nếu có)
├── desktop/                 # Cấu hình giao diện Desktop (GNOME / Dconf)
│   ├── gnome_settings.dconf
│   ├── gnome_extensions.txt # UUID các GNOME extensions cài thêm
│   ├── themes/              # Shell theme tự tạo (thanh trên xanh lá đậm)
│   └── theme_summary.txt
├── vscode/                  # Cấu hình Visual Studio Code
│   ├── settings.json
│   ├── keybindings.json
│   └── extensions.txt
└── cursor/                  # Cấu hình Cursor Editor (nếu có)
    ├── settings.json
    ├── keybindings.json
    └── extensions.txt
```

---

## 🚀 Cách sử dụng

### 1. Đóng gói cấu hình từ máy hiện tại (Backup)

Mở terminal thông thường trên máy Ubuntu và chạy:

```bash
cd ~/config_ubuntu
chmod +x backup.sh install.sh
./backup.sh
```

Script sẽ tự động:
1. Xuất danh sách toàn bộ các package APT và Snap bạn đã cài đặt thủ công.
2. Sao chép các file cấu hình Shell (`.bashrc`, `.profile`, `.bash_aliases`, `.gitconfig` đã lọc sạch thông tin nhạy cảm).
3. Xuất toàn bộ giao diện GNOME/Dconf (theme MacTahoe, icon, phím tắt, dock...).
4. Xuất settings và danh sách extensions của VS Code / Cursor.
5. Quét bảo mật tự động kiểm tra rò rỉ API key / Private key trước khi lưu.

### 2. Đẩy cấu hình lên GitHub (Push)

Sau khi `backup.sh` chạy xong và kiểm tra an toàn:

```bash
git add .
git commit -m "feat: backup ubuntu system settings and dotfiles"
git push -u origin main
```

*(Nếu GitHub yêu cầu đăng nhập, bạn sử dụng Personal Access Token - PAT hoặc SSH Key của mình).*

---

## 🔄 Cách khôi phục trên máy mới (Restore / Setup)

Khi bạn cài lại Ubuntu hoặc chuyển sang máy tính mới:

1. Cài đặt `git` nếu chưa có:
   ```bash
   sudo apt update && sudo apt install -y git
   ```
2. Clone repository này về:
   ```bash
   git clone https://github.com/tranduc2204/config_ubuntu.git ~/config_ubuntu
   cd ~/config_ubuntu
   chmod +x install.sh
   ```
3. Chạy script khôi phục:
   ```bash
   ./install.sh
   ```
   Script sẽ hỏi xác nhận và tự động:
   * Thêm lại các repo APT bên thứ ba + khoá ký, rồi cài lại các gói APT (gói nào lỗi thì bỏ qua, không dừng cả quá trình). Driver NVIDIA/kernel được bỏ qua để Ubuntu tự chọn (`sudo ubuntu-drivers install`).
   * Cài lại Snap apps (đúng channel, tự thêm `--classic` khi cần) và Flatpak apps (Flathub).
   * Sao lưu cấu hình cũ (nếu có) rồi áp dụng cấu hình shell `.bashrc`, `.profile`.
   * Cài theme + icon MacTahoe và chép shell theme tự tạo vào `~/.themes`.
   * Tải và cài lại GNOME extensions từ extensions.gnome.org (bản hợp với phiên bản GNOME của máy mới).
   * Nạp lại giao diện GNOME, phím tắt, dock (bản dconf cũ được backup trước).
   * Khôi phục settings + keybindings và cài lại extensions của VS Code và Cursor.
   * Cuối cùng in ra danh sách mục cài lỗi, các file `.deb` và AppImage cần tải tay.

   Sau khi chạy xong, **đăng xuất và đăng nhập lại** để theme và extensions có hiệu lực.

---

## 🔒 An toàn & Bảo mật
* File `.gitignore` đã được cấu hình chặt chẽ để **loại trừ tuyệt đối**:
  * Private SSH keys (`~/.ssh/id_*`)
  * Git credentials (`~/.git-credentials`)
  * AI & Cloud auth (`~/.gemini`, `~/.claude`, `~/.docker`, `~/.aws`, `~/.kaggle`)
  * File lịch sử lệnh chứa password (`.bash_history`, `.zsh_history`)
* Script `backup.sh` tích hợp sẵn bộ lọc phát hiện chuỗi nghi vấn API Key trước khi commit.
