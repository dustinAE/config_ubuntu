#!/usr/bin/env bash
# ==============================================================================
# Script khôi phục cấu hình máy tính Ubuntu (Restore / Setup Script)
# Cài lại phần mềm (APT + repo bên thứ ba, Snap, Flatpak), theme, GNOME extensions,
# cấu hình shell, giao diện desktop, VS Code / Cursor.
# Mỗi bước đều hỏi xác nhận; lỗi ở một bước không làm dừng các bước khác.
# ==============================================================================

set -uo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
OLD_CONFIG_BACKUP="$HOME/.config_backup_$BACKUP_TIMESTAMP"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

FAILED=()   # các mục cài lỗi, in ra ở cuối

ask() {
    local reply
    read -p "$1 (y/N): " -n 1 -r reply
    echo
    [[ $reply =~ ^[Yy]$ ]]
}

section() { echo -e "\n${BLUE}=== $1 ===${NC}"; }
ok()      { echo -e "  ${GREEN}✓${NC} $1"; }
warn()    { echo -e "  ${YELLOW}⚠ $1${NC}"; }

# Đọc file danh sách, bỏ dòng trống và comment
read_list() { grep -v -E '^\s*(#|$)' "$1" 2>/dev/null; }

echo -e "${BLUE}======================================================${NC}"
echo -e "${BLUE}  BẮT ĐẦU KHÔI PHỤC CẤU HÌNH HỆ THỐNG UBUNTU          ${NC}"
echo -e "${BLUE}======================================================${NC}"

mkdir -p "$OLD_CONFIG_BACKUP"
echo -e "${YELLOW}Cấu hình cũ trên máy hiện tại (nếu có) sẽ được sao lưu tại: $OLD_CONFIG_BACKUP${NC}"

# Công cụ cần cho các bước sau
sudo apt update
sudo apt install -y git curl python3 || warn "Không cài được git/curl/python3, một số bước có thể lỗi"

# ------------------------------------------------------------------------------
# 1. REPO APT BÊN THỨ BA + PACKAGES APT
# ------------------------------------------------------------------------------
section "1. Phần mềm APT"

if [ -d "$REPO_DIR/packages/apt-sources" ] && ask "Thêm lại các repo APT bên thứ ba (Chrome, VS Code, Docker, Cursor, Notion, PPA...)?"; then
    for k in "$REPO_DIR"/packages/apt-keyrings/*.keyring; do
        [ -f "$k" ] || continue
        dest="/$(basename "$k" .keyring | sed 's#__#/#g')"
        sudo install -D -m 644 "$k" "$dest" && ok "Khoá $dest"
    done
    for s in "$REPO_DIR"/packages/apt-sources/*; do
        [ -f "$s" ] || continue
        sudo install -m 644 "$s" "/etc/apt/sources.list.d/$(basename "$s")" && ok "Repo $(basename "$s")"
    done
    sudo apt update || warn "apt update báo lỗi ở một số repo, vẫn tiếp tục"
fi

if [ -f "$REPO_DIR/packages/apt_manual_packages.txt" ] && ask "Cài lại toàn bộ APT packages từ danh sách?"; then
    # Bỏ driver/kernel (để Ubuntu tự chọn theo phần cứng máy mới) và các gói .deb tải tay
    APT_SKIP='^(nvidia-|linux-modules-|linux-image-|linux-headers-|linux-generic|libnvidia-)'
    read_list "$REPO_DIR/packages/apt_manual_packages.txt" | grep -v -E "$APT_SKIP" \
        | grep -v -x -F -f <(read_list "$REPO_DIR/packages/manual_debs.txt"; echo "__none__") \
        > "$WORK_DIR/apt.txt"

    # Thử cài một lần cho nhanh; nếu lỗi (thường do 1 gói không có) thì cài từng gói
    if xargs -r -a "$WORK_DIR/apt.txt" sudo apt install -y; then
        ok "Đã cài $(wc -l < "$WORK_DIR/apt.txt") APT packages"
    else
        warn "Cài một lần thất bại, chuyển sang cài từng gói..."
        while read -r p; do
            sudo apt install -y "$p" </dev/null >/dev/null 2>&1 && ok "$p" || { warn "Lỗi: $p"; FAILED+=("apt: $p"); }
        done < "$WORK_DIR/apt.txt"
    fi
    echo -e "  Driver NVIDIA: chạy ${BLUE}sudo ubuntu-drivers install${NC} để Ubuntu tự chọn driver phù hợp."
fi

# ------------------------------------------------------------------------------
# 2. SNAP
# ------------------------------------------------------------------------------
section "2. Phần mềm Snap"
if [ -f "$REPO_DIR/packages/snap_apps.txt" ] && command -v snap &>/dev/null && ask "Cài lại các Snap apps (Brave, Spotify, Postman, Notion...)?"; then
    while read -r name channel classic; do
        args=("$name" "--channel=$channel")
        [ "$classic" = "classic" ] && args+=("--classic")
        if snap list "$name" &>/dev/null; then
            ok "$name (đã có)"
        elif sudo snap install "${args[@]}"; then
            ok "$name"
        else
            warn "Lỗi: $name"; FAILED+=("snap: $name")
        fi
    done < <(read_list "$REPO_DIR/packages/snap_apps.txt")
fi

# ------------------------------------------------------------------------------
# 3. FLATPAK
# ------------------------------------------------------------------------------
section "3. Phần mềm Flatpak"
if [ -s "$REPO_DIR/packages/flatpak_packages.txt" ] && ask "Cài lại các Flatpak apps (Gear Lever...)?"; then
    command -v flatpak &>/dev/null || sudo apt install -y flatpak
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    while read -r app remote; do
        flatpak install --user -y --noninteractive "${remote:-flathub}" "$app" && ok "$app" \
            || { warn "Lỗi: $app"; FAILED+=("flatpak: $app"); }
    done < <(read_list "$REPO_DIR/packages/flatpak_packages.txt")
fi

# ------------------------------------------------------------------------------
# 4. CẤU HÌNH SHELL
# ------------------------------------------------------------------------------
section "4. Cấu hình Shell"
restore_file() {
    local src="$1"
    local dest="$2"
    if [ -f "$src" ]; then
        if [ -f "$dest" ]; then
            cp "$dest" "$OLD_CONFIG_BACKUP/$(basename "$dest")"
        fi
        cp "$src" "$dest"
        ok "Đã khôi phục $(basename "$dest") (đã backup bản cũ)"
    fi
}

restore_file "$REPO_DIR/shell/.bashrc" "$HOME/.bashrc"
restore_file "$REPO_DIR/shell/.profile" "$HOME/.profile"
restore_file "$REPO_DIR/shell/.bash_aliases" "$HOME/.bash_aliases"
restore_file "$REPO_DIR/shell/.zshrc" "$HOME/.zshrc"
restore_file "$REPO_DIR/shell/.p10k.zsh" "$HOME/.p10k.zsh"

if [ -f "$REPO_DIR/shell/starship.toml" ]; then
    mkdir -p "$HOME/.config"
    restore_file "$REPO_DIR/shell/starship.toml" "$HOME/.config/starship.toml"
fi

# ------------------------------------------------------------------------------
# 5. THEME & ICON
# ------------------------------------------------------------------------------
section "5. Theme & Icon"
if ask "Cài theme MacTahoe (GTK + libadwaita) và icon MacTahoe?"; then
    sudo apt install -y sassc libglib2.0-dev-bin libxml2-utils || true
    if git clone --depth 1 https://github.com/vinceliuice/MacTahoe-gtk-theme.git "$WORK_DIR/gtk"; then
        (cd "$WORK_DIR/gtk" && ./install.sh -t all -l) && ok "MacTahoe GTK theme" \
            || { warn "Lỗi cài MacTahoe GTK theme"; FAILED+=("theme: MacTahoe-gtk"); }
    fi
    if git clone --depth 1 https://github.com/vinceliuice/MacTahoe-icon-theme.git "$WORK_DIR/icon"; then
        (cd "$WORK_DIR/icon" && ./install.sh) && ok "MacTahoe icon theme" \
            || { warn "Lỗi cài MacTahoe icon theme"; FAILED+=("theme: MacTahoe-icon"); }
    fi
fi

# Shell theme tự tạo (thanh trên xanh lá đậm) - dconf ở bước 7 trỏ tới theme này
if [ -d "$REPO_DIR/desktop/themes" ]; then
    mkdir -p "$HOME/.themes"
    cp -r "$REPO_DIR/desktop/themes/." "$HOME/.themes/"
    ok "Đã chép shell theme tự tạo vào ~/.themes"
fi

# ------------------------------------------------------------------------------
# 6. GNOME EXTENSIONS
# ------------------------------------------------------------------------------
section "6. GNOME Extensions"
if [ -f "$REPO_DIR/desktop/gnome_extensions.txt" ] && command -v gnome-extensions &>/dev/null \
    && ask "Tải và cài lại các GNOME extensions từ extensions.gnome.org?"; then
    SHELL_VER="$(gnome-shell --version | grep -oE '[0-9]+' | head -1)"
    while read -r uuid; do
        url=$(curl -fsSL "https://extensions.gnome.org/extension-info/?uuid=${uuid}&shell_version=${SHELL_VER}" 2>/dev/null \
            | python3 -c 'import json,sys; print(json.load(sys.stdin).get("download_url",""))' 2>/dev/null)
        if [ -n "$url" ] && curl -fsSL "https://extensions.gnome.org${url}" -o "$WORK_DIR/ext.zip" \
            && gnome-extensions install --force "$WORK_DIR/ext.zip"; then
            ok "$uuid"
        else
            warn "Lỗi: $uuid (không có bản cho GNOME $SHELL_VER?)"; FAILED+=("gnome-ext: $uuid")
        fi
    done < <(read_list "$REPO_DIR/desktop/gnome_extensions.txt")
    echo -e "  Extensions sẽ bật sau khi ${BLUE}đăng xuất và đăng nhập lại${NC}."
fi

# ------------------------------------------------------------------------------
# 7. GIAO DIỆN GNOME & DCONF
# ------------------------------------------------------------------------------
section "7. Giao diện GNOME (dconf)"
if [ -f "$REPO_DIR/desktop/gnome_settings.dconf" ] && command -v dconf &>/dev/null; then
    if ask "Khôi phục giao diện Desktop, dock, phím tắt GNOME?"; then
        dconf dump /org/gnome/ > "$OLD_CONFIG_BACKUP/gnome_settings.dconf" 2>/dev/null || true
        dconf load /org/gnome/ < "$REPO_DIR/desktop/gnome_settings.dconf" && ok "Đã nạp lại cấu hình GNOME dconf"
    fi
fi

# ------------------------------------------------------------------------------
# 8. VS CODE & CURSOR
# ------------------------------------------------------------------------------
section "8. VS Code & Cursor"

restore_editor() {   # $1 = tên, $2 = thư mục trong repo, $3 = thư mục User, $4 = lệnh CLI
    local name="$1" src="$2" dest="$3" cli="$4"
    [ -d "$src" ] || return 0
    mkdir -p "$dest"
    for f in settings.json keybindings.json; do
        [ -f "$src/$f" ] && cp "$src/$f" "$dest/$f"
    done
    ok "Đã khôi phục settings của $name"
    if [ -s "$src/extensions.txt" ] && command -v "$cli" &>/dev/null && ask "Cài lại các extension của $name?"; then
        while read -r ext; do
            "$cli" --install-extension "$ext" --force >/dev/null 2>&1 && ok "$ext" \
                || { warn "Lỗi: $ext"; FAILED+=("$name ext: $ext"); }
        done < <(read_list "$src/extensions.txt")
    fi
}

restore_editor "VS Code" "$REPO_DIR/vscode" "$HOME/.config/Code/User" code
restore_editor "Cursor" "$REPO_DIR/cursor" "$HOME/.config/Cursor/User" cursor

# ------------------------------------------------------------------------------
# TỔNG KẾT: những thứ phải làm tay
# ------------------------------------------------------------------------------
echo -e "\n${GREEN}======================================================${NC}"
echo -e "${GREEN}  KHÔI PHỤC HOÀN TẤT                                  ${NC}"
echo -e "${GREEN}======================================================${NC}"

if [ ${#FAILED[@]} -gt 0 ]; then
    echo -e "\n${RED}Các mục cài lỗi (${#FAILED[@]}):${NC}"
    printf '  - %s\n' "${FAILED[@]}"
fi

if [ -s "$REPO_DIR/packages/manual_debs.txt" ]; then
    echo -e "\n${YELLOW}Ứng dụng cài bằng file .deb tải tay - hãy tải lại từ trang chủ rồi chạy 'sudo apt install ./file.deb':${NC}"
    read_list "$REPO_DIR/packages/manual_debs.txt" | sed 's/^/  - /'
fi

if [ -s "$REPO_DIR/packages/appimages.txt" ]; then
    echo -e "\n${YELLOW}AppImage cần tải lại thủ công (có thể dùng Gear Lever để quản lý):${NC}"
    read_list "$REPO_DIR/packages/appimages.txt" | sed 's/^/  - /'
fi

echo -e "\nKhuyến nghị: ${BLUE}đăng xuất và đăng nhập lại${NC} (hoặc khởi động lại máy) để áp dụng theme, extensions và shell."
