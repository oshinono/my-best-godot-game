#!/usr/bin/env bash
set -euo pipefail

godot=${1:?usage: bash tools/ci_selftest.sh /path/to/godot}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
log=$scratch/check.log

run() {
  local profile=$scratch/$1 marker=$2
  shift 2
  mkdir -p "$profile"
  HOME="$profile" XDG_DATA_HOME="$profile/data" "$godot" --headless --path . "$@" 2>&1 | tee "$log"
  if grep -Eq '(^|[[:space:]])(SCRIPT )?ERROR:' "$log"; then exit 1; fi
  if [[ -n "$marker" ]]; then grep -Fq -- "$marker" "$log"; fi
}

# На чистом checkout gui/theme/custom ссылается на .ctex до первого --import.
if [[ ! -d .godot/imported ]]; then
  mkdir -p "$scratch/warmup"
  HOME="$scratch/warmup" XDG_DATA_HOME="$scratch/warmup/data" "$godot" --headless --path . --import >/dev/null 2>&1 || true
fi
run import '' --import
run game '[selftest] PASS' res://scenes/game.tscn --quit-after 180 -- --selftest
run save 'Save transactions OK' --script res://tools/check_save_transactions.gd --quit-after 240 -- --dev-tools
run ui 'UI layout and gesture routing OK' --script res://tools/check_ui_layout.gd --quit-after 540
run choice '[choice_popup] OK' --script res://tools/check_choice_popup.gd --quit-after 180
run board '[board_center] OK' --script res://tools/check_board_center.gd --quit-after 180
run sprite '[sprite_layout] OK' --script res://tools/check_sprite_layout.gd --quit-after 180
run scroll '[touch_scroll] OK' --script res://tools/check_touch_scroll.gd
run dev-off 'Dev gates OK (opt-in=false' --script res://tools/check_dev_gates.gd --quit-after 180
run dev-on 'Dev gates OK (opt-in=true' --script res://tools/check_dev_gates.gd --quit-after 180 -- --dev-tools
python3 tools/check_locale.py
