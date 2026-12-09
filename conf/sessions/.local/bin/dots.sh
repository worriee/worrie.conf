#!/usr/bin/env bash
# dots.sh — daily 6 PM backup: dotfiles -> linux-dotfiles repo -> GitHub.
# Lanes: (1) dotfile mirror to common/ (dconf keybinding dumps = silent lane),
#        (2) change-gated git commit + push.
# Console: ONE summary line per run (mirrored into dots.log).
set -u

HOME_DIR=/home/julry
REPO=/home/julry/repo/linux-dotfiles
COMMON="$REPO/common"
LOG=/home/julry/.local/state/dots.log
mkdir -p "$(dirname "$LOG")"
log() { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
say() { echo "  dots.sh | $*"; log "dots.sh | $*"; }

log "=== dots start ==="

SYNC_CHANGED=()
SYNC_DELETED=()
RS=(-a -i --delete --delete-excluded --exclude='*~' --filter='P .gitignore')

# EXCLUDES — folders never copied into the repo mirror. Excludes only what exists in Backups (line 49).
# Already-synced copies of excluded paths are auto-deleted from the repo on next run (--delete-excluded).
# make sure no trailing "/" they are exact continuation paths of Backups.
EXCLUDES=(
  'plugins/'
  '.changelog-2.1'
  '.firstlaunch'
  'projects/'
  'plans/'
  'notices/'
  'file-history/'
  'cache/'
  'history.jsonl'

)
for x in "${EXCLUDES[@]}"; do RS+=(--exclude="$x"); done

# opencode lane: mirror ONLY owner-picked items (caveman/, plugins/, opencode.jsonc|json)
OC=(-a -i --delete --exclude='*~'
    --filter='P .gitignore'
    --include='caveman/'    --include='caveman/**'
    --include='plugins/'    --include='plugins/**'
    --include='opencode.jsonc' --include='opencode.json'
    --exclude='.*' --exclude='*'
    --delete-excluded)

# rsync wrapper: records changed + deleted file basenames
sync_rsync(){
  local out line
  out=$(rsync "$@" 2>&1) || true
  while IFS= read -r line; do
    case "$line" in
      '>f'*|'<f'*|'>L'*|'cL'*) local n="${line##* }"; SYNC_CHANGED+=("$n") ;;
      '*deleting'*) local d="${line##* }"; SYNC_DELETED+=("$d") ;;
    esac
  done <<< "$out"
}

# Backups
sync_rsync "${RS[@]}" "$HOME_DIR/.bashrc" "$COMMON/.bashrc"
sync_rsync "${RS[@]}" "$HOME_DIR/.commandcode/" "$COMMON/.commandcode/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/fish/config.fish" "$COMMON/.config/fish/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/kitty/" "$COMMON/.config/kitty/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/fastfetch/" "$COMMON/.config/fastfetch/"
sync_rsync "${OC[@]}" "$HOME_DIR/.config/opencode/" "$COMMON/.config/opencode/"
sync_rsync "${RS[@]}" "$HOME_DIR/.secrets/" "$COMMON/.secrets/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/zed/" "$COMMON/.config/zed/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/mpv/" "$COMMON/.config/mpv/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/spotatui/youtube_playlists.yml" "$COMMON/.config/spotatui/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/systemd/user/" "$COMMON/.config/systemd/user/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/starship.toml" "$COMMON/.config/starship.toml"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/niri/" "$COMMON/.config/niri/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/dms/" "$COMMON/.config/dms/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/gtk-4.0/" "$COMMON/.config/gtk-4.0/"
sync_rsync "${RS[@]}" "$HOME_DIR/.config/gtk-3.0/" "$COMMON/.config/gtk-3.0/"

# dconf keybindings — silent lane (still dumps to repo, never counted in output)
dconf dump /org/gnome/desktop/wm/keybindings/             > "$REPO/gnome/dconf/wm-keybindings.dconf" 2>/dev/null || true
dconf dump /org/gnome/shell/keybindings/                  > "$REPO/gnome/dconf/shell-keybindings.dconf" 2>/dev/null || true
dconf dump /org/gnome/mutter/keybindings/                 > "$REPO/gnome/dconf/mutter-keybindings.dconf" 2>/dev/null || true
dconf dump /org/gnome/settings-daemon/plugins/media-keys/ > "$REPO/gnome/dconf/media-keys.dconf" 2>/dev/null || true

SYNC_N=${#SYNC_CHANGED[@]}
SYNC_SEG="synced: $SYNC_N files"
if [ "$SYNC_N" -gt 0 ]; then
  names=""
  for nm in "${SYNC_CHANGED[@]:0:3}"; do
    if [ -n "$names" ]; then names="$names, $nm"; else names="$nm"; fi
  done
  [ "$SYNC_N" -gt 3 ] && names="$names +$((SYNC_N - 3)) more"
  SYNC_SEG="synced: $SYNC_N files ($names)"
fi

DEL_N=${#SYNC_DELETED[@]}
DEL_SEG=""
if [ "$DEL_N" -gt 0 ]; then
  dnames=""
  for nm in "${SYNC_DELETED[@]:0:3}"; do
    if [ -n "$dnames" ]; then dnames="$dnames, $nm"; else dnames="$nm"; fi
  done
  [ "$DEL_N" -gt 3 ] && dnames="$dnames +$((DEL_N - 3)) more"
  DEL_SEG=" | removed: $DEL_N files ($dnames)"
fi

cd "$REPO" || { log "repo path missing: $REPO"; exit 1; }
GIT_SEG="git: no changes — nothing to commit"
if ! git add -A 2>>"$LOG"; then
  GIT_SEG="git: ERROR. git add failed (details in dots.log)"
else
  if ! git diff --cached --quiet; then
    msg="automated backup: $(date '+%-m-%-d-%Y %-l:%M %p')"
    c_out=$(git commit -m "$msg" 2>&1); c_rc=$?
    if [ "$c_rc" -ne 0 ]; then
      log "commit failed"
      GIT_SEG="git: ERROR. $(printf '%s\n' "$c_out" | grep -Em2 'fatal:|error:' | sed 's/^[[:space:]]*//' | paste -sd ' | ' -)"
      GIT_SEG="${GIT_SEG% | }"
      GIT_SEG="${GIT_SEG:-git: ERROR. commit failed}"
    else
      log "committed: $msg"
      push_out=$(git push origin main 2>&1); push_rc=$?
      if [ "$push_rc" -eq 0 ]; then
        log "pushed origin/main"
        GIT_SEG="git: PUSHED. msg \"$msg\""
      else
        log "push failed — will retry next run"
        GIT_SEG="git: ERROR. $(printf '%s\n' "$push_out" | grep -Em2 '^\s*!|^fatal:|^error:' | sed 's/^[[:space:]]*//' | paste -sd ' | ' -)"
        GIT_SEG="${GIT_SEG:-git: ERROR. $(printf '%s\n' "$push_out" | head -1)}"
      fi
    fi
  fi
fi

say "$SYNC_SEG$DEL_SEG | $GIT_SEG"
log "=== dots done ==="
