#!/usr/bin/env bash
# common-setup.sh — Restore this repo's dotfiles onto a fresh laptop.
# Direction: repo -> $HOME. Reverse of dots.sh (which backs up $HOME -> repo).
# Run from inside the cloned repo:  bash common-setup.sh
# Lane list without changing anything:  bash common-setup.sh --check
#
# Lane list  : parsed from dots.sh at run time, so a new sync_rsync line is
#              picked up automatically. Frozen list when dots.sh is unreadable.
# Source home: most common /home/<name> across the copied files.
# Never deletes anything on the machine. Every replaced file keeps a .pre-restore copy.

set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
COMMON="$REPO/common"
# Ask the OS for this account's real home. $HOME can be overridden by a wrapper,
# so the account database is the authority.
HOME_DIR="$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6)"
[ -n "${HOME_DIR:-}" ] || HOME_DIR="${HOME:-}"
if [ -z "${HOME_DIR:-}" ]; then
    echo "Cannot determine this account's home directory." >&2
    exit 1
fi
DOTS_SH="${DOTS_SH:-$HOME_DIR/.local/bin/dots.sh}"

OK()   { printf '  \033[32m[ok]\033[0m %s\n' "$*"; }
WARN() { printf '  \033[33m[!!]\033[0m %s\n' "$*"; }
STEP() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

FAILED_STEPS=()

# Reverse of dots.sh's RS: no deletion flag (a restore must never remove files the
# new laptop already has), plus --backup so every replaced file survives.
RS=(-a --backup --suffix=.pre-restore --exclude='*~' --exclude='*.wants/')

# Frozen lanes, used only when dots.sh is unreadable. They go stale — vendoring
# dots.sh into this repo is the real fix.
FALLBACK_LANES=(
    .bashrc
    .config/fish/config.fish
    .config/kitty/
    .config/fastfetch/
    .config/opencode/
    .config/zed/
    .config/mpv/
    .config/spotatui/youtube_playlists.yml
    .config/systemd/user/
    .config/starship.toml
    .config/niri/
    .config/dms/
    .config/gtk-4.0/
    .config/gtk-3.0/
)

lane_files() { # every file under every lane target, NUL-separated
    for _rel in "${LANES[@]}"; do
        [ -e "$HOME_DIR/$_rel" ] || continue
        if [ -d "$HOME_DIR/$_rel" ]; then
            find "$HOME_DIR/$_rel" -type f -print0 2>/dev/null
        else
            printf '%s\0' "$HOME_DIR/$_rel"
        fi
    done
    unset _rel
}

# ------------------------------------------------
# 0. Guards
# ------------------------------------------------
if [ ! -d "$COMMON" ]; then
    echo "common/ not found next to this script. Run it from inside the cloned repo." >&2
    exit 1
fi
if [ "$REPO" = "$HOME_DIR" ]; then
    echo "Refusing to run: the repo IS your home directory." >&2
    exit 1
fi

echo "==============================================="
echo " Common dotfiles restore (repo -> \$HOME)"
echo " repo  : $REPO"
echo " user  : $(whoami)  home: $HOME_DIR"
echo "==============================================="

# ------------------------------------------------
# 1. Discover the lanes from dots.sh
# ------------------------------------------------
# dots.sh carries one sync_rsync line per lane:
#   sync_rsync "${RS[@]}" "$HOME_DIR/.config/kitty/"  "$COMMON/.config/kitty/"
# Parse only the home side. Replaying both arguments in reverse breaks the spotatui
# lane, which is a FILE backed up into a DIRECTORY.
STEP "Discovering lanes"
LANES=()
if [ -r "$DOTS_SH" ]; then
    mapfile -t LANES < <(sed -n 's|^sync_rsync .*"\$HOME_DIR/\([^"]*\)".*|\1|p' "$DOTS_SH")
    [ "${#LANES[@]}" -gt 0 ] && OK "${#LANES[@]} lanes from $DOTS_SH" \
                             || WARN "no sync_rsync lanes found in $DOTS_SH"
else
    WARN "dots.sh not readable at $DOTS_SH"
fi
if [ "${#LANES[@]}" -eq 0 ]; then
    LANES=("${FALLBACK_LANES[@]}")
    WARN "using the frozen lane list (${#LANES[@]} lanes) — set DOTS_SH=<path> to override"
fi

if [ "${1:-}" = "--check" ]; then
    STEP "Lane check (no changes made)"
    for _rel in "${LANES[@]}"; do
        [ -e "$COMMON/$_rel" ] && printf '  present  %s\n' "$_rel" \
                               || printf '  MISSING  %s\n' "$_rel"
    done
    exit 0
fi

# ------------------------------------------------
# 2. Copy the lanes (repo -> $HOME)
# ------------------------------------------------
STEP "Copying dotfiles into $HOME_DIR"
for _rel in "${LANES[@]}"; do
    if [ ! -e "$COMMON/$_rel" ]; then
        WARN "missing in repo: common/$_rel — skipped"
        FAILED_STEPS+=("missing: common/$_rel")
        continue
    fi
    mkdir -p "$(dirname "$HOME_DIR/$_rel")"
    if rsync "${RS[@]}" "$COMMON/$_rel" "$HOME_DIR/$_rel"; then
        OK "$_rel"
    else
        WARN "copy failed: common/$_rel"
        FAILED_STEPS+=("copy failed: common/$_rel")
    fi
done
unset _rel

# ------------------------------------------------
# 3. Work out this machine's source home
# ------------------------------------------------
STEP "Detecting the source home path"
SOURCE_HOME="$(
    while IFS= read -r -d '' _f; do grep -oIE '/home/[A-Za-z0-9._-]+' "$_f"; done < <(lane_files) \
        | grep -vxE '/home/(root|lib|lib64|share|opt|usr|bin|sbin|etc|var|tmp|proc|sys|dev|run)' \
        | sort | uniq -c | sort -rn | head -n 1 | sed 's/^[[:space:]]*[0-9]*[[:space:]]*//'
)"
if [ -z "$SOURCE_HOME" ] || [ "$SOURCE_HOME" = "$HOME_DIR" ]; then
    OK "no hardcoded home path to rewrite"
    SOURCE_HOME=""
else
    OK "source home: $SOURCE_HOME -> target: $HOME_DIR"
fi

# ------------------------------------------------
# 4. Rewrite it in every copied file that carries it
# ------------------------------------------------
if [ -n "$SOURCE_HOME" ]; then
    STEP "Rewriting $SOURCE_HOME"
    _n=0
    while IFS= read -r -d '' _f; do
        grep -Iq "$SOURCE_HOME" "$_f" 2>/dev/null || continue
        sed -i "s|$SOURCE_HOME|$HOME_DIR|g" "$_f" && _n=$((_n + 1))
    done < <(lane_files)
    OK "$_n file(s) rewritten"

    # A silent miss here means a broken config on the new laptop, so re-scan.
    STEP "Verifying"
    _left="$(while IFS= read -r -d '' _f; do grep -lI "$SOURCE_HOME" "$_f" 2>/dev/null; done < <(lane_files))"
    if [ -z "${_left:-}" ]; then
        OK "no $SOURCE_HOME left in the restored files"
    else
        WARN "still contains $SOURCE_HOME:"
        printf '%s\n' "$_left" | sed 's|^|       |'
        FAILED_STEPS+=("leftover source home path")
    fi
    unset _left
fi

# ------------------------------------------------
# 5. Enable the user services
# ------------------------------------------------
# The repo ships absolute symlinks under *.wants/ pointing at the OLD home. They are
# excluded from the copy above and re-created here instead.
STEP "Enabling user services"
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload 2>/dev/null || true
    for _unit in freellmapi.service backup-daily.timer ; do
        if [ ! -f "$HOME_DIR/.config/systemd/user/$_unit" ]; then
            WARN "$_unit not present — not enabled"
        elif systemctl --user enable "$_unit" >/dev/null 2>&1; then
            OK "enabled $_unit"
        else
            WARN "could not enable $_unit"
            FAILED_STEPS+=("enable: $_unit")
        fi
    done
    unset _unit
else
    WARN "systemctl not found — services not enabled"
    FAILED_STEPS+=("systemctl missing")
fi

# ------------------------------------------------
# 6. Summary
# ------------------------------------------------
STEP "Summary"
if [ "${#FAILED_STEPS[@]}" -eq 0 ]; then
    OK "all steps completed"
else
    WARN "${#FAILED_STEPS[@]} step(s) need attention:"
    for _s in "${FAILED_STEPS[@]}"; do printf '       - %s\n' "$_s"; done
    unset _s
fi
echo
echo "  Restored : repo -> $HOME_DIR"
echo "  Lanes    : ${#LANES[@]}"
echo "  Backups  : any replaced file is kept beside it as <name>.pre-restore"
echo "  Next     : log out and back in so the shell and services reload"
