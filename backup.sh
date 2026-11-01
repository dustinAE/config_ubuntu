#!/usr/bin/env bash
# ==============================================================================
# Script đóng gói cấu hình máy tính Ubuntu (Dotfiles & System Settings Backup)
# Tự động xuất package, cấu hình shell, giao diện desktop, và VS Code/Cursor.
# ==============================================================================

set -uo pipefail

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_DIR"

echo -e "${BLUE}======================================================${NC}"
echo -e "${BLUE}  BẮT ĐẦU ĐÓNG GÓI CẤU HÌNH HỆ THỐNG UBUNTU          ${NC}"
echo -e "${BLUE}======================================================${NC}"

# Tạo các thư mục lưu trữ
mkdir -p "$REPO_DIR/packages"
mkdir -p "$REPO_DIR/shell"
mkdir -p "$REPO_DIR/desktop"
mkdir -p "$REPO_DIR/vscode"
mkdir -p "$REPO_DIR/cursor"

# ------------------------------------------------------------------------------
# 1. SAO LƯU DANH SÁCH PACKAGES (APT, SNAP, FLATPAK)
# ------------------------------------------------------------------------------
echo -e "\n${YELLOW}[1/5] Xuất danh sách phần mềm đã cài đặt...${NC}"

# APT packages được cài đặt thủ công (không bao gồm thư viện phụ thuộc tự sinh)
if command -v apt-mark &>/dev/null; then
    if apt-mark showmanual | sort > "$REPO_DIR/packages/apt_manual_packages.txt" 2>/dev/null; then
        echo -e "  ${GREEN}✓${NC} Đã lưu danh sách APT packages thủ công ($(wc -l < "$REPO_DIR/packages/apt_manual_packages.txt") packages)"
    else
        echo -e "  ${YELLOW}⚠ Không thể chạy apt-mark (bỏ qua)${NC}"
    fi
fi

# Toàn bộ danh sách APT/dpkg selections để tham khảo khi cần khôi phục chi tiết
if command -v dpkg &>/dev/null; then
    if dpkg --get-selections > "$REPO_DIR/packages/dpkg_selections.txt" 2>/dev/null; then
        echo -e "  ${GREEN}✓${NC} Đã lưu chi tiết dpkg selections"
    fi
fi

# Snap packages
if command -v snap &>/dev/null; then
    if snap list > "$REPO_DIR/packages/snap_packages.txt" 2>/dev/null; then
        echo -e "  ${GREEN}✓${NC} Đã lưu danh sách Snap packages"
    else
        echo -e "  ${YELLOW}⚠ Không thể đọc snap list (bỏ qua)${NC}"
    fi
fi

# Snap apps để cài lại: "tên channel classic|-" (bỏ base/runtime, snap sẽ tự kéo về)
if command -v snap &>/dev/null; then
    SNAP_SKIP='^(bare|snapd|core[0-9]*|gnome-[0-9].*|gtk-common-themes|mesa-.*|wine-platform.*|gaming-graphics-.*)$'
    snap list 2>/dev/null | tail -n +2 | awk -v skip="$SNAP_SKIP" '
        $1 !~ skip {
            ch = $4; sub(/\/…$/, "", ch); n = split(ch, p, "/"); if (n > 2) ch = p[1] "/" p[2]
            print $1, ch, ($NF ~ /classic/ ? "classic" : "-")
        }' > "$REPO_DIR/packages/snap_apps.txt"
    echo -e "  ${GREEN}✓${NC} Đã lưu danh sách Snap apps để cài lại ($(wc -l < "$REPO_DIR/packages/snap_apps.txt") apps)"
fi

# Flatpak (nếu có): "app_id remote"
if command -v flatpak &>/dev/null; then
    flatpak list --app --columns=application,origin > "$REPO_DIR/packages/flatpak_packages.txt" 2>/dev/null || true
    echo -e "  ${GREEN}✓${NC} Đã lưu danh sách Flatpak packages"
fi

# Repo APT bên thứ ba (Chrome, VS Code, Docker, Cursor, PPA...) + khoá ký của chúng.
# Khoá được lưu với tên mã hoá đường dẫn: /usr/share/keyrings/x.gpg -> usr__share__keyrings__x.gpg.keyring
if [ -d /etc/apt/sources.list.d ]; then
    rm -rf "$REPO_DIR/packages/apt-sources" "$REPO_DIR/packages/apt-keyrings"
    mkdir -p "$REPO_DIR/packages/apt-sources" "$REPO_DIR/packages/apt-keyrings"
    for f in /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
        [ -f "$f" ] || continue
        case "$(basename "$f")" in ubuntu.sources|d-apt.list) continue ;; esac
        keys=$(grep -oiE 'signed-by[=:] *(/[^] ]+)' "$f" | sed -E 's/^[^/]*//')
        missing=0
        for key in $keys; do [ -r "$key" ] || missing=1; done
        if [ $missing -eq 1 ]; then
            echo -e "  ${YELLOW}⚠ Bỏ qua repo $(basename "$f") (thiếu khoá ký trên máy này)${NC}"
            continue
        fi
        cp "$f" "$REPO_DIR/packages/apt-sources/"
        for key in $keys; do
            cp "$key" "$REPO_DIR/packages/apt-keyrings/$(echo "${key#/}" | sed 's#/#__#g').keyring"
        done
    done
    echo -e "  ${GREEN}✓${NC} Đã lưu $(ls "$REPO_DIR/packages/apt-sources" | wc -l) repo APT bên thứ ba và $(ls "$REPO_DIR/packages/apt-keyrings" | wc -l) khoá ký"
fi

# Gói APT cài từ file .deb tải tay (không có repo nào cung cấp) -> phải tải lại thủ công
if [ -f "$REPO_DIR/packages/apt_manual_packages.txt" ]; then
    : > "$REPO_DIR/packages/manual_debs.txt"
    while read -r p; do
        pol=$(apt-cache policy "$p" 2>/dev/null)
        if echo "$pol" | grep -q '/var/lib/dpkg/status' && ! echo "$pol" | grep -qE 'https?://'; then
            echo "$p" >> "$REPO_DIR/packages/manual_debs.txt"
        fi
    done < "$REPO_DIR/packages/apt_manual_packages.txt"
    echo -e "  ${GREEN}✓${NC} Đã ghi danh sách gói .deb tải tay ($(wc -l < "$REPO_DIR/packages/manual_debs.txt") gói)"
fi

# AppImage (chỉ lưu tên file, phải tải lại thủ công)
find "$HOME/Applications" "$HOME/AppImages" -maxdepth 1 -iname '*.appimage' -printf '%f\n' 2>/dev/null | sort > "$REPO_DIR/packages/appimages.txt"
echo -e "  ${GREEN}✓${NC} Đã ghi danh sách AppImage ($(wc -l < "$REPO_DIR/packages/appimages.txt") file)"

# ------------------------------------------------------------------------------
# 2. SAO LƯU CẤU HÌNH SHELL & TERMINAL
# ------------------------------------------------------------------------------
echo -e "\n${YELLOW}[2/5] Sao lưu cấu hình Shell (Bash / Zsh)...${NC}"

copy_if_exists() {
    local src="$1"
    local dest="$2"
    if [ -f "$src" ] && [ -r "$src" ]; then
        if cp -L "$src" "$dest" 2>/dev/null; then
            echo -e "  ${GREEN}✓${NC} Đã lưu $(basename "$src")"
        else
            echo -e "  ${YELLOW}⚠ Không có quyền đọc $(basename "$src")${NC}"
        fi
    fi
}

copy_if_exists "$HOME/.bashrc" "$REPO_DIR/shell/.bashrc"
copy_if_exists "$HOME/.profile" "$REPO_DIR/shell/.profile"
copy_if_exists "$HOME/.bash_aliases" "$REPO_DIR/shell/.bash_aliases"
copy_if_exists "$HOME/.zshrc" "$REPO_DIR/shell/.zshrc"
copy_if_exists "$HOME/.p10k.zsh" "$REPO_DIR/shell/.p10k.zsh"
copy_if_exists "$HOME/.config/starship.toml" "$REPO_DIR/shell/starship.toml"

# Sao lưu cấu hình Git an toàn (loại bỏ token/credential)
if [ -f "$HOME/.gitconfig" ] && [ -r "$HOME/.gitconfig" ]; then
    grep -v -i -E "(credential|password|token|secret)" "$HOME/.gitconfig" > "$REPO_DIR/shell/.gitconfig" 2>/dev/null || true
    echo -e "  ${GREEN}✓${NC} Đã lưu cấu hình Git an toàn (đã lọc credentials)"
fi

# ------------------------------------------------------------------------------
# 3. SAO LƯU GIAO DIỆN & SETTINGS DESKTOP (GNOME / DCONF)
# ------------------------------------------------------------------------------
echo -e "\n${YELLOW}[3/5] Sao lưu giao diện Desktop (GNOME / Theme / Phím tắt)...${NC}"

if command -v dconf &>/dev/null; then
    if dconf dump /org/gnome/ > "$REPO_DIR/desktop/gnome_settings.dconf" 2>/dev/null; then
        echo -e "  ${GREEN}✓${NC} Đã xuất cấu hình GNOME dconf (/org/gnome/)"
    fi
fi

if command -v gsettings &>/dev/null; then
    cat <<EOF > "$REPO_DIR/desktop/theme_summary.txt" 2>/dev/null || true
GTK Theme: $(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null || echo "N/A")
Icon Theme: $(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null || echo "N/A")
Cursor Theme: $(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null || echo "N/A")
Font: $(gsettings get org.gnome.desktop.interface font-name 2>/dev/null || echo "N/A")
Monospace Font: $(gsettings get org.gnome.desktop.interface monospace-font-name 2>/dev/null || echo "N/A")
EOF
    echo -e "  ${GREEN}✓${NC} Đã ghi tóm tắt thông tin Theme & Font"
fi

# GNOME extensions cài thêm (UUID), install.sh sẽ tải bản hợp lệ từ extensions.gnome.org
if [ -d "$HOME/.local/share/gnome-shell/extensions" ]; then
    ls "$HOME/.local/share/gnome-shell/extensions" | sort > "$REPO_DIR/desktop/gnome_extensions.txt"
    echo -e "  ${GREEN}✓${NC} Đã lưu danh sách GNOME extensions ($(wc -l < "$REPO_DIR/desktop/gnome_extensions.txt") extensions)"
fi

# Shell theme tự tạo (vd. Yaru-viridian-greenpanel: thanh trên xanh lá đậm)
for t in "$HOME"/.themes/Yaru-*; do
    [ -f "$t/gnome-shell/gnome-shell.css" ] || continue
    mkdir -p "$REPO_DIR/desktop/themes/$(basename "$t")/gnome-shell"
    cp "$t/gnome-shell/gnome-shell.css" "$REPO_DIR/desktop/themes/$(basename "$t")/gnome-shell/"
    echo -e "  ${GREEN}✓${NC} Đã lưu shell theme tự tạo $(basename "$t")"
done

# ------------------------------------------------------------------------------
# 4. SAO LƯU VS CODE & CURSOR SETTINGS
# ------------------------------------------------------------------------------
echo -e "\n${YELLOW}[4/5] Sao lưu cấu hình Code Editors (VS Code / Cursor)...${NC}"

# VS Code
VSCODE_USER_DIR="$HOME/.config/Code/User"
if [ -d "$VSCODE_USER_DIR" ]; then
    [ -f "$VSCODE_USER_DIR/settings.json" ] && cp "$VSCODE_USER_DIR/settings.json" "$REPO_DIR/vscode/settings.json" 2>/dev/null || true
    [ -f "$VSCODE_USER_DIR/keybindings.json" ] && cp "$VSCODE_USER_DIR/keybindings.json" "$REPO_DIR/vscode/keybindings.json" 2>/dev/null || true
    echo -e "  ${GREEN}✓${NC} Đã lưu settings & keybindings của VS Code"
fi
if command -v code &>/dev/null; then
    code --list-extensions > "$REPO_DIR/vscode/extensions.txt" 2>/dev/null || true
    [ -s "$REPO_DIR/vscode/extensions.txt" ] && echo -e "  ${GREEN}✓${NC} Đã xuất danh sách extensions của VS Code"
fi

# Cursor Editor
CURSOR_USER_DIR="$HOME/.config/Cursor/User"
if [ -d "$CURSOR_USER_DIR" ]; then
    [ -f "$CURSOR_USER_DIR/settings.json" ] && cp "$CURSOR_USER_DIR/settings.json" "$REPO_DIR/cursor/settings.json" 2>/dev/null || true
    [ -f "$CURSOR_USER_DIR/keybindings.json" ] && cp "$CURSOR_USER_DIR/keybindings.json" "$REPO_DIR/cursor/keybindings.json" 2>/dev/null || true
    echo -e "  ${GREEN}✓${NC} Đã lưu settings & keybindings của Cursor"
fi
if command -v cursor &>/dev/null; then
    cursor --list-extensions > "$REPO_DIR/cursor/extensions.txt" 2>/dev/null || true
    [ -s "$REPO_DIR/cursor/extensions.txt" ] && echo -e "  ${GREEN}✓${NC} Đã xuất danh sách extensions của Cursor"
fi

# ------------------------------------------------------------------------------
# 5. KIỂM TRA BẢO MẬT & QUÉT SECRET TRƯỚC KHI COMMIT
# ------------------------------------------------------------------------------
echo -e "\n${YELLOW}[5/5] Quét bảo mật tự động kiểm tra rò rỉ secret...${NC}"

SUSPICIOUS_PATTERNS="(PRIVATE KEY|ghp_[A-Za-z0-9_]{36}|github_pat_[A-Za-z0-9_]{50,}|AKIA[0-9A-Z]{16}|bearer [A-Za-z0-9\._-]{20,})"
FOUND_SECRETS=0

while IFS= read -r file; do
    if grep -E -q -i "$SUSPICIOUS_PATTERNS" "$file" 2>/dev/null; then
        echo -e "  ${RED}⚠ CẢNH BÁO: Phát hiện chuỗi nhạy cảm có thể là API Key/Token trong: $file${NC}"
        FOUND_SECRETS=1
    fi
done < <(find "$REPO_DIR" -type f ! -path "$REPO_DIR/.git/*" ! -name "backup.sh" 2>/dev/null)

if [ $FOUND_SECRETS -eq 0 ]; then
    echo -e "  ${GREEN}✓ Kiểm tra an toàn hoàn tất: Không tìm thấy Private Key hay API Key lộ liễu.${NC}"
else
    echo -e "  ${RED}Vui lòng mở file cảnh báo ở trên để xóa secret trước khi đẩy lên GitHub!${NC}"
fi

echo -e "\n${GREEN}======================================================${NC}"
echo -e "${GREEN}  HOÀN TẤT ĐÓNG GÓI THÀNH CÔNG!                       ${NC}"
echo -e "${GREEN}======================================================${NC}"
echo -e "Bây giờ bạn có thể kiểm tra các file trong thư mục này và push lên GitHub:"
echo -e "  ${BLUE}cd \"$REPO_DIR\"${NC}"
echo -e "  ${BLUE}git status${NC}"
echo -e "  ${BLUE}git add .${NC}"
echo -e "  ${BLUE}git commit -m \"feat: backup ubuntu system settings and dotfiles\"${NC}"
echo -e "  ${BLUE}git push -u origin main${NC}\n"
