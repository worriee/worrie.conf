#!/usr/bin/env bash
# organize.sh — sort loose files in the home folders by type.
# Usage: organize.sh [--dry-run]
set -u

DRY_RUN=0
[ "${1:-}" = "--dry-run" ] && DRY_RUN=1

DOCS=/home/julry/Documents
PICS=/home/julry/Pictures
MD=/home/julry/Obsidian
VIDS=/home/julry/Videos
MUSIC=/home/julry/Music
OTHERS=/home/julry/Others

SOURCES=(/home/julry/Downloads /home/julry/Documents /home/julry/Pictures
         /home/julry/Videos /home/julry/Music /home/julry/Desktop)
EXCLUDE=/home/julry/Videos/ani-cli
LOG=/home/julry/.local/state/organize.log

log() { printf '%s  %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }
say() { echo "  organize.sh | $*"; log "organize.sh | $*"; }

declare -A DEST=(
  [docx]=$DOCS [doc]=$DOCS [pdf]=$DOCS [ppt]=$DOCS [pptx]=$DOCS
  [xls]=$DOCS [xlsx]=$DOCS [csv]=$DOCS [odt]=$DOCS [ods]=$DOCS
  [odp]=$DOCS [rtf]=$DOCS
  [jpg]=$PICS [jpeg]=$PICS [png]=$PICS [webp]=$PICS [gif]=$PICS
  [bmp]=$PICS [tif]=$PICS [tiff]=$PICS [avif]=$PICS [heic]=$PICS [svg]=$PICS
  [md]=$MD
  [mp4]=$VIDS [mkv]=$VIDS [webm]=$VIDS [avi]=$VIDS [mov]=$VIDS
  [m4v]=$VIDS [wmv]=$VIDS [flv]=$VIDS
  [mp3]=$MUSIC [wav]=$MUSIC [flac]=$MUSIC [ogg]=$MUSIC [m4a]=$MUSIC
  [opus]=$MUSIC [aac]=$MUSIC [wma]=$MUSIC
)

mkdir -p "$(dirname "$LOG")"
declare -A COUNT=()
moved=0

for src in "${SOURCES[@]}"; do
  [ -d "$src" ] || continue
  while IFS= read -r -d '' f; do
    case "$f" in "$EXCLUDE"*) continue ;; esac

    base=${f##*/}
    ext=${base##*.}
    [ "$ext" = "$base" ] && ext=""          # no dot -> no extension
    if [ -z "$ext" ]; then
      dest=$OTHERS
    else
      ext=$(printf '%s' "$ext" | tr 'A-Z' 'a-z')
      dest=${DEST[$ext]:-$OTHERS}
    fi

    [ "$(dirname "$f")" = "$dest" ] && continue   # already in the right folder

    target=$dest/$base
    if [ -e "$target" ]; then
      stem=${base%.*}
      [ "$stem" = "$base" ] && stem=$base      # no extension -> whole name is stem
      e=""; [ "$ext" ] && e=".$ext"
      n=1
      while [ -e "$target" ]; do
        target=$dest/${stem}_$(date +%Y-%m-%d_%H%M)_$n$e
        n=$((n + 1))
      done
    fi

    if [ "$DRY_RUN" = 1 ]; then
      printf 'DRY  %s -> %s\n' "$f" "$target"
    else
      destbase=${dest##*/}
      if mkdir -p "$dest" && mv -- "$f" "$target"; then
        printf '%s  %s -> %s\n' "$(date '+%F %T')" "$f" "$target" >> "$LOG"
        COUNT[$destbase]=$(( ${COUNT[$destbase]:-0} + 1 ))
      fi
    fi
    moved=$((moved + 1))
  done < <(find "$src" -maxdepth 1 -type f ! -name '.*' -print0)
done

if [ "$DRY_RUN" = 1 ]; then
  echo "would move: $moved file(s)"
else
  parts=""
  for label in Documents Pictures Obsidian Videos Music Others; do
    c=${COUNT[$label]:-0}
    [ "$c" -gt 0 ] && parts="$parts, $label: $c"
  done
  if [ "$moved" -gt 0 ]; then
    say "organize: $moved moved — ${parts:2}"
  else
    say "organize: 0 moved"
  fi
fi
