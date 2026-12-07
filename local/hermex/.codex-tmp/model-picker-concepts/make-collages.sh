#!/usr/bin/env bash
set -euo pipefail

ROOT="/Users/Kosta/LocalDev/hermex/.codex-tmp/model-picker-concepts"
ATTACHMENT="/tmp/codex-remote-attachments/019ff6e0-e098-7541-bfa2-48ae6b8102e4/F89442B4-0F2F-4846-8CCE-D9A33F4C79B1/1-Pasted-Image-1.jpg"
FONT="/System/Library/Fonts/SFNS.ttf"
BOARD_W=4096
BOARD_H=3072
PHONE_W=792
PHONE_H=1716

make_phone() {
  local source="$1"
  local target="$2"
  magick "$source" -auto-orient -resize "${PHONE_W}x${PHONE_H}^" -gravity center \
    -extent "${PHONE_W}x${PHONE_H}" -bordercolor '#00000022' -border 1 "$target"
}

make_label() {
  local mode="$1"
  local number="$2"
  local title="$3"
  local subtitle="$4"
  local target="$5"
  local color='#171614'
  if [[ "$mode" == dark ]]; then color='#F5F1EB'; fi
  magick -size 792x238 xc:none \
    -font "$FONT" -fill "$color" -pointsize 39 -gravity northwest \
    -annotate +0+0 "$number" \
    -pointsize 50 -annotate +78-3 "$title" \
    -fill "$color" -pointsize 27 -annotate +78+66 "$subtitle" \
    "$target"
}

make_board() {
  local mode="$1"
  local background='#F5F1EB'
  local text='#171614'
  local subtext='#6D675F'
  local before="$ROOT/light-before.png"
  if [[ "$mode" == dark ]]; then
    background='#11110F'; text='#F5F1EB'; subtext='#ABA49A'; before="$ROOT/dark-before.png"
  fi

  make_phone "$before" "$ROOT/${mode}-before-phone.png"
  make_phone "$ROOT/${mode}-option-1.png" "$ROOT/${mode}-option-1-phone.png"
  make_phone "$ROOT/${mode}-option-2.png" "$ROOT/${mode}-option-2-phone.png"
  make_phone "$ROOT/${mode}-option-3.png" "$ROOT/${mode}-option-3-phone.png"
  make_label "$mode" '01' 'Focused two-step' 'Provider first, then a quiet model list.' "$ROOT/${mode}-label-1.png"
  make_label "$mode" '02' 'Search-first palette' 'Fastest global switching and filtering.' "$ROOT/${mode}-label-2.png"
  make_label "$mode" '03' 'Visual model library' 'Best for browsing richer model metadata.' "$ROOT/${mode}-label-3.png"

  magick -size "${BOARD_W}x${BOARD_H}" "xc:${background}" \
    -font "$FONT" -fill "$text" -pointsize 94 -gravity northwest \
    -annotate +128+92 'Hermex model picker' \
    -fill "$subtext" -pointsize 38 -annotate +128+214 "Current vs. three redesign directions · ${mode^} mode" \
    -fill "$subtext" -pointsize 27 -annotate +128+296 'Concept exploration grounded in the current SwiftUI provider, model, favorites, recents, search, and custom-model flow.' \
    -fill "$subtext" -pointsize 32 -annotate +128+436 'BEFORE' \
    -fill "$subtext" -pointsize 32 -annotate +1152+436 'AFTER' \
    "$ROOT/${mode}-board-base.png"

  magick "$ROOT/${mode}-board-base.png" \
    "$ROOT/${mode}-before-phone.png" -geometry +128+520 -composite \
    "$ROOT/${mode}-option-1-phone.png" -geometry +1152+520 -composite \
    "$ROOT/${mode}-option-2-phone.png" -geometry +2176+520 -composite \
    "$ROOT/${mode}-option-3-phone.png" -geometry +3200+520 -composite \
    "$ROOT/${mode}-label-1.png" -geometry +1152+2320 -composite \
    "$ROOT/${mode}-label-2.png" -geometry +2176+2320 -composite \
    "$ROOT/${mode}-label-3.png" -geometry +3200+2320 -composite \
    -font "$FONT" -fill "$subtext" -pointsize 30 -gravity northwest \
    -annotate +128+2320 'Current sheet' \
    -pointsize 25 -annotate +128+2380 'Custom form dominates; provider groups sit below.' \
    -fill "$text" -pointsize 32 -annotate +128+2788 'Recommendation: Option 1' \
    -fill "$subtext" -pointsize 28 -annotate +128+2848 'It improves hierarchy the most while preserving the app’s native sheet vocabulary and existing data model.' \
    "$ROOT/hermex-model-picker-${mode}-collage.png"
}

make_phone "$ATTACHMENT" "$ROOT/light-before.png"
make_board light
make_board dark

magick "$ROOT/hermex-model-picker-light-collage.png" "$ROOT/hermex-model-picker-dark-collage.png" \
  -append "$ROOT/hermex-model-picker-all-modes-collage.png"
