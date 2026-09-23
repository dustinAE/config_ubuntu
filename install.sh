#!/usr/bin/env bash
# ==============================================================================
# Script khôi phục cấu hình máy tính Ubuntu (Restore / Setup Script)
# Tự động cài đặt lại package, cấu hình shell, giao diện desktop, và extensions.
# ==============================================================================

set -euo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
OLD_CONFIG_BACKUP="$HOME/.config_backup_$BACKUP_TIMESTAMP"

echo -e "${BLUE}======================================================${NC}"
echo -e "${BLUE}  BẮT ĐẦU KHÔI PHỤC CẤU HÌNH HỆ THỐNG UBUNTU          ${NC}"
echo -e "${BLUE}======================================================${NC}"

# Tạo thư mục lưu trữ cấu hình cũ trước khi ghi đè để an toàn 100%
mkdir -p "$OLD_CONFIG_BACKUP"
echo -e "${YELLOW}Cấu hình cũ trên máy hiện tại (nếu có) sẽ được sao lưu tại: $OLD_CONFIG_BACKUP${NC}\n"

# ------------------------------------------------------------------------------
# 1. KHÔI PHỤC PACKAGES (APT)
# ------------------------------------------------------------------------------
if [ -f "$REPO_DIR/packages/apt_manual_packages.txt" ]; then
    read -p "Bạn có muốn cài đặt lại toàn bộ APT packages từ danh sách? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${BLUE}Cập nhật apt và cài đặt packages...${NC}"
        sudo apt update
        # Lọc bỏ các dòng trống hoặc comment nếu có
        grep -v -E '^\s*#' "$REPO_DIR/packages/apt_manual_packages.txt" | xargs -r sudo apt install -y || {
            echo -e "${YELLOW}Một số packages có thể không tìm thấy trong repo mới, bỏ qua lỗi và tiếp tục...${NC}"
        }
        echo -e "${GREEN}✓ Hoàn tất cài đặt APT packages.${NC}"
    fi
fi

# ------------------------------------------------------------------------------
# 2. KHÔI PHỤC CẤU HÌNH SHELL
# ------------------------------------------------------------------------------
echo -e "\n${BLUE}Khôi phục cấu hình Shell...${NC}"
restore_file() {
    local src="$1"
    local dest="$2"
    if [ -f "$src" ]; then
        if [ -f "$dest" ]; then
            cp "$dest" "$OLD_CONFIG_BACKUP/$(basename "$dest")"
        fi
        cp "$src" "$dest"
        echo -e "  ${GREEN}✓${NC} Đã khôi phục $(basename "$dest") (đã backup bản cũ)"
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
# 3. KHÔI PHỤC GIAO DIỆN GNOME & DCONF
# ------------------------------------------------------------------------------
if [ -f "$REPO_DIR/desktop/gnome_settings.dconf" ] && command -v dconf &>/dev/null; then
    read -p "Bạn có muốn khôi phục giao diện Desktop & phím tắt GNOME? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo -e "${BLUE}Nạp cấu hình dconf GNOME...${NC}"
        dconf load /org/gnome/ < "$REPO_DIR/desktop/gnome_settings.dconf"
        echo -e "${GREEN}✓ Đã nạp lại cấu hình GNOME dconf.${NC}"
    fi
fi

# ------------------------------------------------------------------------------
# 4. KHÔI PHỤC VS CODE & CURSOR SETTINGS
# ------------------------------------------------------------------------------
# VS Code
VSCODE_USER_DIR="$HOME/.config/Code/User"
if [ -d "$REPO_DIR/vscode" ]; then
    mkdir -p "$VSCODE_USER_DIR"
    [ -f "$REPO_DIR/vscode/settings.json" ] && cp "$REPO_DIR/vscode/settings.json" "$VSCODE_USER_DIR/settings.json"
    [ -f "$REPO_DIR/vscode/keybindings.json" ] && cp "$REPO_DIR/vscode/keybindings.json" "$REPO_DIR/vscode/keybindings.json"
    echo -e "${GREEN}✓ Đã khôi phục settings của VS Code.${NC}"
fi

if [ -f "$REPO_DIR/vscode/extensions.txt" ] && command -v code &>/dev/null; then
    read -p "Bạn có muốn tự động cài lại các Extension của VS Code? (y/N): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        while IFS= read -r ext; do
            [ -n "$ext" ] && code --install-extension "$ext" --force || true
        done < "$REPO_DIR/vscode/extensions.txt"
        echo -e "${GREEN}✓ Hoàn tất cài đặt extensions cho VS Code.${NC}"
    fi
fi

# Cursor
CURSOR_USER_DIR="$HOME/.config/Cursor/User"
if [ -d "$REPO_DIR/cursor" ]; then
    mkdir -p "$CURSOR_USER_DIR"
    [ -f "$REPO_DIR/cursor/settings.json" ] && cp "$REPO_DIR/cursor/settings.json" "$CURSOR_USER_DIR/settings.json"
    [ -f "$REPO_DIR/cursor/keybindings.json" ] && cp "$REPO_DIR/cursor/keybindings.json" "$CURSOR_USER_DIR/keybindings.json"
    echo -e "${GREEN}✓ Đã khôi phục settings của Cursor.${NC}"
fi

echo -e "\n${GREEN}======================================================${NC}"
echo -e "${GREEN}  KHÔI PHỤC HOÀN TẤT THÀNH CÔNG!                      ${NC}"
echo -e "${GREEN}======================================================${NC}"
echo -e "Khuyến nghị: Chạy ${BLUE}source ~/.bashrc${NC} hoặc khởi động lại máy để áp dụng đầy đủ mọi thiết lập.\n"
