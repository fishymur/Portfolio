#!/bin/bash
# Shrinks photos for the web, in place: longest side capped at 2048px, JPEG quality 80.
# Camera info (EXIF) is kept, so the gallery still shows the shot details.
# Untouched originals are copied to _originals/ first (git-ignored, never deployed).
#
#   scripts/compress-images.sh              # every photo in the site
#   scripts/compress-images.sh a.jpg b.png  # just these
#
# Runs automatically on every commit via .githooks/pre-commit (macOS: uses the built-in `sips`).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

MAX=2048      # longest edge, px (matches the existing graduation set; sharp on retina in the lightbox)
QUALITY=80    # JPEG quality
MIN_KB=1500   # photos already within MAX are only re-saved above this size, so compressed photos aren't re-encoded again

if [ $# -eq 0 ]; then
  files=()
  while IFS= read -r -d '' f; do files+=("${f#./}"); done < <(find . \( -path ./.git -o -path ./_originals -o -path ./node_modules \) -prune -o -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) -print0)
else
  files=("$@")
fi

saved=0
for f in ${files[@]+"${files[@]}"}; do
  [ -f "$f" ] || continue
  case "$(echo "$f" | tr '[:upper:]' '[:lower:]')" in *.jpg|*.jpeg|*.png) ;; *) continue ;; esac
  case "$f" in _originals/*|og-image.jpg) continue ;; esac
  before=$(stat -f%z "$f")
  w=$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')
  h=$(sips -g pixelHeight "$f" | awk '/pixelHeight/{print $2}')
  long=$(( w > h ? w : h ))
  if [ "$long" -le "$MAX" ] && [ "$before" -le $((MIN_KB * 1024)) ]; then continue; fi

  mkdir -p "_originals/$(dirname "$f")"
  [ -e "_originals/$f" ] || cp -p "$f" "_originals/$f"

  args=()
  [ "$long" -gt "$MAX" ] && args+=(-Z "$MAX")
  case "$(echo "$f" | tr '[:upper:]' '[:lower:]')" in *.png) ;; *) args+=(-s formatOptions "$QUALITY") ;; esac
  tmp="${f%.*}.tmp$$.${f##*.}"
  sips ${args[@]+"${args[@]}"} "$f" --out "$tmp" >/dev/null
  after=$(stat -f%z "$tmp")
  if [ "$after" -lt "$before" ]; then mv "$tmp" "$f"; saved=$((saved + before - after)); echo "  compressed $f  $((before / 1024))KB -> $((after / 1024))KB"
  else rm -f "$tmp"; fi
done
[ "$saved" -gt 0 ] && echo "  saved $((saved / 1048576))MB" || true
