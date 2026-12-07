#!/usr/bin/env bash
set -euo pipefail

ROOT="/Users/Kosta/LocalDev/hermex/.codex-tmp/model-picker-concepts"
FONT="/System/Library/Fonts/SFNS.ttf"
BOARD_W=4096
BOARD_H=3072
PHONE_W=720
PHONE_H=1558

phone() {
  magick "$1" -auto-orient -resize "${PHONE_W}x${PHONE_H}^" -gravity center \
    -extent "${PHONE_W}x${PHONE_H}" -bordercolor '#00000022' -border 1 "$2"
}

board() {
  local mode="$1"
  local bg='#F5F1EB' text='#171614' muted='#6D675F'
  if [[ "$mode" == dark ]]; then bg='#11110F'; text='#F5F1EB'; muted='#AAA39A'; fi

  phone "$ROOT/${mode}-before.png" "$ROOT/${mode}-unified-before-phone.png"
  phone "$ROOT/unified-${mode}.png" "$ROOT/${mode}-unified-picker-phone.png"
  phone "$ROOT/provider-menu-${mode}.png" "$ROOT/${mode}-unified-menu-phone.png"
  phone "$ROOT/provider-edit-${mode}.png" "$ROOT/${mode}-unified-edit-phone.png"

  magick -size "${BOARD_W}x${BOARD_H}" "xc:${bg}" \
    -font "$FONT" -fill "$text" -pointsize 90 -gravity northwest \
    -annotate +128+82 'Hermex unified model + provider picker' \
    -fill "$muted" -pointsize 36 -annotate +128+198 "Before, unified picker, long-press menu, and provider appearance editor · ${mode^} mode" \
    -pointsize 27 -annotate +128+276 'Two independent axes: All / Favorites / Recent changes the model view; provider cards scope the results.' \
    -fill "$muted" -pointsize 29 -annotate +128+430 'BEFORE' \
    -annotate +1120+430 'UNIFIED PICKER' \
    -annotate +2112+430 'LONG PRESS' \
    -annotate +3104+430 'EDIT PROVIDER' \
    "$ROOT/${mode}-unified-board-base.png"

  magick "$ROOT/${mode}-unified-board-base.png" \
    "$ROOT/${mode}-unified-before-phone.png" -geometry +128+500 -composite \
    "$ROOT/${mode}-unified-picker-phone.png" -geometry +1120+500 -composite \
    "$ROOT/${mode}-unified-menu-phone.png" -geometry +2112+500 -composite \
    "$ROOT/${mode}-unified-edit-phone.png" -geometry +3104+500 -composite \
    -font "$FONT" -fill "$text" -pointsize 41 -gravity northwest \
    -annotate +128+2150 'Current sheet' \
    -annotate +1120+2150 'Browse + sort' \
    -annotate +2112+2150 'Manage quickly' \
    -annotate +3104+2150 'Appearance override' \
    -fill "$muted" -pointsize 26 \
    -annotate +128+2210 'Custom form dominates the provider list.' \
    -annotate +1120+2210 'Search, model view, provider scope, then rows.' \
    -annotate +2112+2210 'Edit, default, refresh, or reset appearance.' \
    -annotate +3104+2210 'Display name and artwork; routing ID stays fixed.' \
    -fill "$text" -pointsize 34 -annotate +128+2500 'Artwork strategy' \
    -fill "$muted" -pointsize 27 -annotate +128+2560 'Bundle vetted brand SVGs locally. For every unmapped or custom provider, derive one deterministic fallback from the provider slug.' \
    -pointsize 25 -annotate +128+2620 'Long press edits presentation only. API keys, base URL, models, connection testing, and refresh remain in the existing provider-management flow.' \
    -fill "$text" -pointsize 31 -annotate +128+2840 'Recommended behavior: Favorites and Recent default to All Providers; selecting a provider narrows either view without changing the selected view mode.' \
    "$ROOT/hermex-unified-provider-picker-${mode}-before-after.png"
}

board light
board dark
magick "$ROOT/hermex-unified-provider-picker-light-before-after.png" \
  "$ROOT/hermex-unified-provider-picker-dark-before-after.png" -append \
  "$ROOT/hermex-unified-provider-picker-all-modes-before-after.png"
