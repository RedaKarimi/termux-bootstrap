#!/data/data/com.termux/files/usr/bin/bash
# Termux bootstrap: Claude Code + essentials (+ optional terminal-media stack).
#
# Usage:
#     ./setup.sh             # core: claude + shell + tools
#     ./setup.sh full        # core + chafa/timg/mpv/ffmpeg for terminal media
#
# Skips the LD_PRELOAD shim hack the original dev device needs (TCGETS2 selinux
# kernel quirk) — plain Termux on stock Android 11/12/13 doesn't need it.

set -e
PROFILE="${1:-core}"

if [ -z "${PREFIX:-}" ] || [ ! -d "$PREFIX/bin" ]; then
    echo "This script must be run inside Termux (PREFIX env not set)." >&2
    exit 1
fi

step() { printf '\n==> %s\n' "$*"; }

step "Update package index"
pkg update -y
pkg upgrade -y

step "Core packages"
pkg install -y \
    git openssh gh rsync curl wget unzip \
    nodejs python \
    zsh \
    termux-api \
    inotify-tools

if [ "$PROFILE" = "full" ]; then
    step "Terminal media stack"
    pkg install -y chafa timg mpv ffmpeg libsixel
fi

step "Storage permissions (will prompt once)"
yes | termux-setup-storage || true

step "Claude Code (npm global install)"
# Some npm prefix configurations leak into HOME; force the Termux global path.
mkdir -p "$PREFIX/lib/node_modules"
npm install -g @anthropic-ai/claude-code

step "oh-my-zsh + plugins"
if [ ! -d "$HOME/.oh-my-zsh" ]; then
    RUNZSH=no CHSH=no \
        sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi
mkdir -p "$HOME/.plugins"
[ -d "$HOME/.plugins/zsh-autosuggestions" ] || \
    git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions "$HOME/.plugins/zsh-autosuggestions"
[ -d "$HOME/.plugins/zsh-syntax-highlighting" ] || \
    git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting "$HOME/.plugins/zsh-syntax-highlighting"

step "Shell config"
mkdir -p "$HOME/.local/bin" "$HOME/bin"
if ! grep -q "termux-bootstrap marker" "$HOME/.zshrc" 2>/dev/null; then
    cat >> "$HOME/.zshrc" <<'EOF'

# --- termux-bootstrap marker ---
export PATH="$HOME/.local/bin:$HOME/bin:$PATH"
[ -f "$HOME/.plugins/zsh-autosuggestions/zsh-autosuggestions.zsh" ] && \
    source "$HOME/.plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
[ -f "$HOME/.plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ] && \
    source "$HOME/.plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
EOF
fi

if [ "$PROFILE" = "full" ]; then
    step "mpv config + wrappers"
    mkdir -p "$HOME/.config/mpv"
    cat > "$HOME/.config/mpv/mpv.conf" <<'EOF'
vo=sixel
vo-sixel-alt-screen=no
vo-sixel-fixedpalette=yes
vo-sixel-dither=auto
ao=opensles
fs=no
osd-level=0
EOF
    cat > "$HOME/.local/bin/mpv-fs" <<'EOF'
#!/data/data/com.termux/files/usr/bin/bash
# Fullscreen terminal mpv. Audio is on by default;
# disable with MPV_FS_NOAUDIO=1 or by passing --no-audio.
set -u
cols=$(tput cols 2>/dev/null || echo 80)
lines=$(tput lines 2>/dev/null || echo 24)
audio_args=()
if [ "${MPV_FS_NOAUDIO:-0}" = "1" ]; then
    audio_args+=(--no-audio)
else
    audio_args+=(--ao=opensles)
fi
exec mpv \
    --no-config \
    --profile=fast \
    --hwdec=auto-safe \
    --vo=sixel \
    --vo-sixel-alt-screen=no \
    --vo-sixel-fixedpalette=yes \
    --vo-sixel-dither=none \
    --vo-sixel-rows="$lines" \
    --vo-sixel-cols="$cols" \
    --vo-sixel-buffered=no \
    --framedrop=decoder+vo \
    --video-sync=audio \
    --osd-level=3 \
    --osd-bar=yes \
    --osd-status-msg='${playback-time} / ${duration} (${percent-pos}%)  vf:${estimated-vf-fps:--} drop ${frame-drop-count:0}' \
    --really-quiet=yes \
    --msg-level=all=no \
    --no-resume-playback \
    "${audio_args[@]}" \
    "$@"
EOF
    chmod +x "$HOME/.local/bin/mpv-fs"

    if ! grep -q "termux-bootstrap media marker" "$HOME/.zshrc"; then
        cat >> "$HOME/.zshrc" <<'EOF'

# --- termux-bootstrap media marker ---
alias img='chafa -f iterm'
alias gif='chafa -f iterm --duration=0'
alias sixel='chafa -f sixels'
alias play='mpv-fs'
alias playmute='MPV_FS_NOAUDIO=1 mpv-fs'
alias tplay='timg -p sixel -V'
alias tshow='timg -p sixel'
export ANI_CLI_PLAYER=mpv-fs
export ANI_CLI_NO_DETACH=1
EOF
    fi
fi

step "Default shell -> zsh"
chsh -s zsh || true

cat <<EOF

Done.

  Profile installed: $PROFILE
  Shell: zsh (restart Termux to pick it up)

Next steps:
  1. exit Termux and reopen so zsh starts
  2. claude            # log in to Claude Code
  3. ssh-keygen -t ed25519 && cat ~/.ssh/id_ed25519.pub  # upload to GitHub if you'll use gh

If you want the media stack later:
  ~/work/termux-bootstrap/setup.sh full

EOF
