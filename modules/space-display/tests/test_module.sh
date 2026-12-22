#!/usr/bin/env bash

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULE_DIR="$(dirname "$TEST_DIR")"
DOTFILES_DIR="$(cd "$MODULE_DIR/../.." && pwd)"
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-space-display-module.XXXXXX")"
DESTINATION="$TEMP_DIR/home"
STATE="$TEMP_DIR/state.db"
FAKE_BIN="$TEMP_DIR/bin"
PASSED=0
FAILED=0

cleanup() { rm -rf "$TEMP_DIR"; }
trap cleanup EXIT
pass() { printf '  ✓ %s\n' "$1"; PASSED=$((PASSED + 1)); }
fail() { printf '  ✗ %s\n    Expected: %s\n    Actual:   %s\n' "$1" "$2" "$3"; FAILED=$((FAILED + 1)); }
assert_file() { [[ -f "$1" ]] && pass "$2" || fail "$2" "$1" "missing"; }
assert_executable() { [[ -x "$1" ]] && pass "$2" || fail "$2" "executable $1" "missing or not executable"; }
assert_absent() { [[ ! -e "$1" ]] && pass "$2" || fail "$2" "absent" "$1 exists"; }
assert_contains() { grep -Fq -- "$2" "$1" && pass "$3" || fail "$3" "text containing $2" "$1"; }
assert_not_contains() { ! grep -Fq -- "$2" "$1" && pass "$3" || fail "$3" "text excluding $2" "$1"; }

render_profile() {
  local enabled="$1"
  mkdir -p "$DESTINATION"
  chezmoi -S "$DOTFILES_DIR" -D "$DESTINATION" --persistent-state "$STATE" \
    --override-data "{\"modules\":{\"spaceDisplay\":{\"enabled\":$enabled}}}" \
    apply --exclude=scripts,externals --force >/dev/null
}

printf '================================\nSpace and Display Module Contract Tests\n================================\n'

assert_file "$MODULE_DIR/module.yaml" "module manifest exists"
for helper in bookmarks bookmarks-store create-space close-empty-spaces display-move setup-yabai-sa reset-yabai; do
  assert_executable "$MODULE_DIR/bin/$helper" "module owns $helper"
done
assert_file "$MODULE_DIR/targets/skhdrc.tmpl" "module owns space/display bindings"
assert_file "$MODULE_DIR/targets/yabairc-scripting-addition.tmpl" "module owns scripting-addition policy"
assert_file "$MODULE_DIR/targets/yabairc-spaces.tmpl" "module owns fixed-space policy"

if yq eval '.' "$MODULE_DIR/module.yaml" >/dev/null 2>&1; then pass "module manifest parses as YAML"; else fail "module manifest parses as YAML" "valid YAML" "parse error"; fi
if bash -n "$MODULE_DIR/bin/create-space" \
  && bash -n "$MODULE_DIR/bin/close-empty-spaces" \
  && bash -n "$MODULE_DIR/bin/display-move" \
  && bash -n "$MODULE_DIR/bin/bookmarks-store" \
  && zsh -n "$MODULE_DIR/bin/setup-yabai-sa" \
  && zsh -n "$MODULE_DIR/bin/reset-yabai"; then
  pass "module shell entrypoints parse"
else
  fail "module shell entrypoints parse" "valid shell" "syntax error"
fi

assert_contains "$DOTFILES_DIR/home/dot_skhdrc.tmpl" 'includeTemplate "../modules/space-display/targets/skhdrc.tmpl"' "skhd has one guarded module mount"
assert_contains "$DOTFILES_DIR/home/dot_yabairc.tmpl" 'includeTemplate "../modules/space-display/targets/yabairc-spaces.tmpl"' "yabai mounts fixed-space policy"
assert_contains "$DOTFILES_DIR/home/bin/executable_reset-yabai.tmpl" 'includeTemplate "../modules/space-display/bin/reset-yabai"' "reset-yabai has a thin stable bridge"
assert_contains "$DOTFILES_DIR/home/dot_config/yabai/executable_create-space.tmpl" 'includeTemplate "../modules/space-display/bin/create-space"' "create-space has a thin stable bridge"

mkdir -p "$FAKE_BIN"

# Adjacent display movement preserves the focused window identity.
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == '-m query --windows --window' ]]; then
  printf '%s\n' "{\"id\":42,\"display\":${TEST_DISPLAY:-1}}"
elif [[ "$*" == '-m query --spaces --space' ]]; then
  printf '%s\n' "{\"index\":4,\"uuid\":\"moving-space\",\"display\":${TEST_DISPLAY:-1}}"
elif [[ "$*" == '-m query --spaces' ]]; then
  printf '%s\n' '[{"index":9,"uuid":"other-space"},{"index":7,"uuid":"moving-space"}]'
elif [[ "$*" == '-m query --displays' ]]; then
  default_displays='[{"index":1,"frame":{"x":0,"y":0}},{"index":2,"frame":{"x":-1920,"y":0}}]'
  printf '%s\n' "${TEST_DISPLAYS:-$default_displays}"
else
  printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
fi
EOF
chmod +x "$FAKE_BIN/yabai"
: >"$TEMP_DIR/display.log"
HOME="$TEMP_DIR/runtime-home" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" \
  "$MODULE_DIR/bin/display-move" next
if [[ "$(cat "$TEMP_DIR/display.log")" == $'-m window 42 --display 2\n-m display --focus 2\n-m window --focus 42' ]]; then
  pass "display move preserves move, display focus, and window focus order"
else
  fail "display move preserves move, display focus, and window focus order" "three ordered yabai calls" "$(cat "$TEMP_DIR/display.log")"
fi

# Reverse wrap, reversed display indices, and the single-display no-op.
: >"$TEMP_DIR/display.log"
HOME="$TEMP_DIR/runtime-home" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" \
  "$MODULE_DIR/bin/display-move" prev
assert_contains "$TEMP_DIR/display.log" '-m window 42 --display 2' "left movement follows arrangement despite reversed indices"

for spec in '2 prev 3' '3 next 2' '1 next 3' '1 prev 2'; do
  read -r current direction expected <<<"$spec"
  : >"$TEMP_DIR/display.log"
  PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" TEST_DISPLAY="$current" \
    TEST_DISPLAYS='[{"index":3,"frame":{"x":1920,"y":0}},{"index":1,"frame":{"x":0,"y":0}},{"index":2,"frame":{"x":-1920,"y":0}}]' \
    "$MODULE_DIR/bin/display-move" "$direction"
  assert_contains "$TEMP_DIR/display.log" "-m window 42 --display $expected" "three-display arrangement: $spec"
done
: >"$TEMP_DIR/display.log"
PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" \
  TEST_DISPLAYS='[{"index":1,"frame":{"x":0,"y":0}}]' "$MODULE_DIR/bin/display-move" next
assert_not_contains "$TEMP_DIR/display.log" '--display' "single-display movement is a no-op"

# Whole-Space movement follows the stable UUID after index changes.
for spec in '2 prev 3' '3 next 2' '1 next 3' '1 prev 2'; do
  read -r current direction expected <<<"$spec"
  : >"$TEMP_DIR/display.log"
  PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" TEST_DISPLAY="$current" \
    TEST_DISPLAYS='[{"index":3,"frame":{"x":1920,"y":0}},{"index":1,"frame":{"x":0,"y":0}},{"index":2,"frame":{"x":-1920,"y":0}}]' \
    "$MODULE_DIR/bin/display-move" "$direction" space
  if [[ "$(cat "$TEMP_DIR/display.log")" == "$(printf '%s\n' "-m space 4 --display $expected" '-m space --focus 7')" ]]; then
    pass "whole Space moves and follows its new index: $spec"
  else
    fail "whole Space moves and follows its new index: $spec" "space move then focus 7" "$(cat "$TEMP_DIR/display.log")"
  fi
done
: >"$TEMP_DIR/display.log"
PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/display.log" \
  TEST_DISPLAYS='[{"index":1,"frame":{"x":0,"y":0}}]' "$MODULE_DIR/bin/display-move" next space
if [[ ! -s "$TEMP_DIR/display.log" ]]; then pass "single-display Space movement is a no-op"; else fail "single-display Space movement is a no-op" "no mutations" "$(cat "$TEMP_DIR/display.log")"; fi
assert_contains "$MODULE_DIR/targets/skhdrc.tmpl" 'alt + ctrl - 0x21 : ~/.config/yabai/display-move prev space' "Option Control left bracket moves the Space left"
assert_contains "$MODULE_DIR/targets/skhdrc.tmpl" 'alt + ctrl - 0x1E : ~/.config/yabai/display-move next space' "Option Control right bracket moves the Space right"

# Space creation identifies the new UUID/index rather than assuming index order.
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  '-m display --focus 1')
    printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
    echo 'cannot focus an already focused display.' >&2
    exit 1 ;;
  '-m query --windows --window') printf '%s\n' '{"id":42,"app":"Ghostty","scratchpad":""}' ;;
  '-m query --windows --space')
    if [[ "${TEST_HAS_SIBLING:-0}" == 1 ]]; then
      printf '%s\n' '[{"id":42},{"id":43}]'
    else
      printf '%s\n' '[{"id":42}]'
    fi ;;
  '-m query --displays --display') printf '%s\n' '{"index":1}' ;;
  '-m query --spaces')
    if [[ -f "$SPACE_CREATED_STATE" ]]; then
      printf '%s\n' '[{"uuid":"old","index":1,"display":1},{"uuid":"new","index":2,"display":1}]'
    else
      printf '%s\n' '[{"uuid":"old","index":1,"display":1}]'
    fi
    ;;
  '-m space --create') : >"$SPACE_CREATED_STATE"; printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG" ;;
  *) printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG" ;;
esac
EOF
chmod +x "$FAKE_BIN/yabai"
: >"$TEMP_DIR/create.log"
HOME="$TEMP_DIR/runtime-home" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/create.log" SPACE_CREATED_STATE="$TEMP_DIR/created" \
  "$MODULE_DIR/bin/create-space" focus
if grep -Fxq -- '-m space --create' "$TEMP_DIR/create.log" \
  && grep -Fxq -- '-m display --focus 1' "$TEMP_DIR/create.log" \
  && grep -Fxq -- '-m space --focus 2' "$TEMP_DIR/create.log"; then
  pass "create-space finds and focuses the newly created space"
else
  fail "create-space finds and focuses the newly created space" "create, display focus, space 2 focus" "$(cat "$TEMP_DIR/create.log")"
fi

# Option+n must survive yabai's already-focused error, with and without a move.
AUTO_HOME="$TEMP_DIR/auto-home"
mkdir -p "$AUTO_HOME/.config/yabai"
printf '#!/usr/bin/env bash\nexit 0\n' >"$AUTO_HOME/.config/yabai/close_empty_spaces.sh"
chmod +x "$AUTO_HOME/.config/yabai/close_empty_spaces.sh"
for sibling in 0 1; do
  : >"$TEMP_DIR/auto.log"
  rm -f "$TEMP_DIR/auto-created"
  if HOME="$AUTO_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/auto.log" \
    SPACE_CREATED_STATE="$TEMP_DIR/auto-created" TEST_HAS_SIBLING="$sibling" \
    "$MODULE_DIR/bin/create-space" auto; then
    pass "Option+n completes on the focused display (sibling=$sibling)"
  else
    fail "Option+n completes on the focused display (sibling=$sibling)" "zero exit status" "failed"
  fi
  assert_contains "$TEMP_DIR/auto.log" '-m space --create' "Option+n creates a space (sibling=$sibling)"
  assert_contains "$TEMP_DIR/auto.log" '-m space --focus 2' "Option+n focuses the new space (sibling=$sibling)"
  if [[ "$sibling" == 1 ]]; then
    assert_contains "$TEMP_DIR/auto.log" '-m window 42 --space 2' "Option+n moves the focused window when a sibling remains"
  else
    assert_not_contains "$TEMP_DIR/auto.log" '-m window 42 --space' "Option+n leaves a lone window in place"
  fi
done

# Command+Option+n preserves the app's Command+n action and moves the new window.
cat >"$FAKE_BIN/python3" <<'EOF'
#!/usr/bin/env bash
cat >"$SPACE_DISPLAY_KEY_LOG.source"
printf '%s\n' "$*" >>"$SPACE_DISPLAY_KEY_LOG"
[[ -f "$SPACE_DISPLAY_LOG.rule" || "${TEST_RULE_FAIL:-0}" == 1 ]] || exit 90
printf '%s\n' 'post Command+n' >>"$SPACE_DISPLAY_LOG"
[[ "${TEST_POST_FAIL:-0}" != 1 ]] || exit 1
rm -f "$SPACE_DISPLAY_LOG.revealed"
[[ "${TEST_NO_NEW_WINDOW:-0}" == 1 ]] || : >"$NEW_WINDOW_STATE"
EOF
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  '-m query --spaces --space') printf '%s\n' '{"index":1}' ;;
  '-m space --focus 1') exit 1 ;; # yabai rejects focusing the already active space
  '-m rule --add --one-shot '*)
    printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
    [[ "${TEST_RULE_FAIL:-0}" != 1 ]] || exit 1
    : >"$SPACE_DISPLAY_LOG.rule" ;;
  '-m rule --remove '*)
    printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
    rm -f "$SPACE_DISPLAY_LOG.rule" ;;
  '-m window 42 --opacity 0.0')
    printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
    : >"$SPACE_DISPLAY_LOG.revealed" ;;
  '-m window 42 --space '*)
    printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
    [[ "${TEST_MOVE_FAIL:-0}" != 1 ]] || exit 1 ;;
  '-m query --windows')
    if [[ -f "$NEW_WINDOW_STATE" ]]; then
      opacity=0.0001
      [[ ! -f "$SPACE_DISPLAY_LOG.revealed" ]] || opacity=0
      printf '[{"id":41,"app":"Safari","opacity":0.0001},{"id":42,"app":"Safari","opacity":%s,"space":%s},{"id":99,"app":"Other","opacity":0.0001}]\n' "$opacity" "${TEST_NEW_SPACE:-2}"
    else
      printf '%s\n' '[{"id":41,"app":"Safari"}]'
    fi
    ;;
  '-m query --windows --window')
    if [[ -f "$NEW_WINDOW_STATE" ]]; then
      printf '%s\n' '{"id":41,"pid":123,"app":"Safari","scratchpad":""}'
    else
      printf '%s\n' '{"id":41,"pid":123,"app":"Safari","scratchpad":""}'
    fi
    ;;
  '-m query --windows --space') printf '%s\n' '[{"id":41,"scratchpad":""},{"id":42,"scratchpad":""}]' ;;
  '-m query --displays --display') printf '%s\n' '{"index":1}' ;;
  '-m query --spaces')
    if [[ -f "$SPACE_CREATED_STATE" ]]; then
      printf '%s\n' '[{"uuid":"old","index":1,"display":1},{"uuid":"new","index":2,"display":1}]'
    else
      printf '%s\n' '[{"uuid":"old","index":1,"display":1}]'
    fi
    ;;
  '-m space --create') : >"$SPACE_CREATED_STATE"; printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG" ;;
  *) printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG" ;;
esac
EOF
NEW_WINDOW_HOME="$TEMP_DIR/new-window-home"
mkdir -p "$NEW_WINDOW_HOME/.config/yabai"
cat >"$NEW_WINDOW_HOME/.config/yabai/close_empty_spaces.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$FAKE_BIN/python3" "$FAKE_BIN/yabai" "$NEW_WINDOW_HOME/.config/yabai/close_empty_spaces.sh"
: >"$TEMP_DIR/new-window.log"
: >"$TEMP_DIR/key.log"
rm -f "$TEMP_DIR/new-window-created" "$TEMP_DIR/new-window-focused"
HOME="$NEW_WINDOW_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/new-window.log" \
  SPACE_DISPLAY_KEY_LOG="$TEMP_DIR/key.log" SPACE_CREATED_STATE="$TEMP_DIR/new-window-created" \
  NEW_WINDOW_STATE="$TEMP_DIR/new-window-focused" "$MODULE_DIR/bin/create-space" new-window
if grep -Fxq -- '- 123' "$TEMP_DIR/key.log" \
  && grep -Fxq -- '-m window 42 --space 2' "$TEMP_DIR/new-window.log" \
  && grep -Fxq -- '-m space --focus 2' "$TEMP_DIR/new-window.log" \
  && grep -Fxq -- '-m window --focus 42' "$TEMP_DIR/new-window.log"; then
  pass "create-space new-window runs Command+n and moves the newly focused window"
else
  fail "create-space new-window runs Command+n and moves the newly focused window" "direct Command+n to PID 123 and window 42 on space 2" "$(cat "$TEMP_DIR/key.log"; cat "$TEMP_DIR/new-window.log")"
fi

assert_contains "$TEMP_DIR/key.log.source" 'cg.CGEventPostToPid(int(sys.argv[1]), event)' "Command+n bypasses global event taps"
assert_not_contains "$MODULE_DIR/bin/create-space" 'skhd -k "cmd - n"' "Command+n cannot recursively invoke its skhd binding"

: >"$TEMP_DIR/new-window.log"
rm -f "$TEMP_DIR/new-window-focused" "$TEMP_DIR/new-window-created"
HOME="$NEW_WINDOW_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/new-window.log" \
  SPACE_DISPLAY_KEY_LOG="$TEMP_DIR/key.log" SPACE_CREATED_STATE="$TEMP_DIR/new-window-created" \
  NEW_WINDOW_STATE="$TEMP_DIR/new-window-focused" "$MODULE_DIR/bin/create-space" current-window
assert_contains "$TEMP_DIR/new-window.log" '-m window 42 --space 1' "Command+n moves only the new window to the original space"
assert_contains "$TEMP_DIR/new-window.log" '-m window --focus 42' "Command+n focuses the new window when the original space is already active"
assert_not_contains "$TEMP_DIR/new-window.log" '--create' "Command+n does not create a space"

cat >"$FAKE_BIN/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$FAKE_BIN/sleep"
: >"$TEMP_DIR/new-window.log"
rm -f "$TEMP_DIR/new-window-focused" "$TEMP_DIR/new-window-created"
HOME="$NEW_WINDOW_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/new-window.log" \
  SPACE_DISPLAY_KEY_LOG="$TEMP_DIR/key.log" SPACE_CREATED_STATE="$TEMP_DIR/new-window-created" \
  NEW_WINDOW_STATE="$TEMP_DIR/new-window-focused" TEST_NO_NEW_WINDOW=1 "$MODULE_DIR/bin/create-space" new-window
assert_not_contains "$TEMP_DIR/new-window.log" '--space' "no new window never relocates an existing window"
assert_not_contains "$TEMP_DIR/new-window.log" '--create' "no new window never creates an empty space"
assert_absent "$TEMP_DIR/new-window.log.rule" "timeout removes an unconsumed hiding rule"

# Creation-time hiding must precede the native action, and reveal follows placement.
for scenario in normal already-placed move-failed post-failed rule-failed; do
  : >"$TEMP_DIR/new-window.log"
  rm -f "$TEMP_DIR/new-window-focused" "$TEMP_DIR/new-window-created" "$TEMP_DIR/new-window.log.revealed"
  move_fail=0; post_fail=0; rule_fail=0; new_space=2
  case "$scenario" in
    already-placed) new_space=1 ;;
    move-failed) move_fail=1 ;;
    post-failed) post_fail=1 ;;
    rule-failed) rule_fail=1 ;;
  esac
  HOME="$NEW_WINDOW_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/new-window.log" \
    SPACE_DISPLAY_KEY_LOG="$TEMP_DIR/key.log" SPACE_CREATED_STATE="$TEMP_DIR/new-window-created" \
    NEW_WINDOW_STATE="$TEMP_DIR/new-window-focused" TEST_NEW_SPACE="$new_space" \
    TEST_MOVE_FAIL="$move_fail" TEST_POST_FAIL="$post_fail" TEST_RULE_FAIL="$rule_fail" \
    "$MODULE_DIR/bin/create-space" current-window
  status=$?
  if [[ "$scenario" == move-failed ]]; then
    [[ "$status" != 0 ]] && pass "move failure remains an error" || fail "move failure remains an error" "nonzero" "$status"
  else
    [[ "$status" == 0 ]] && pass "$scenario completes" || fail "$scenario completes" "zero" "$status"
  fi
  assert_absent "$TEMP_DIR/new-window.log.rule" "$scenario leaves no hiding rule"
  assert_not_contains "$TEMP_DIR/new-window.log" 'window 41 --opacity' "$scenario preserves existing app windows"
  assert_not_contains "$TEMP_DIR/new-window.log" 'window 99 --opacity' "$scenario preserves other apps"
  if [[ "$scenario" == normal || "$scenario" == already-placed || "$scenario" == move-failed ]]; then
    assert_contains "$TEMP_DIR/new-window.log" '-m window 42 --opacity 0.0' "$scenario reveals the new window"
  fi
  if [[ "$scenario" == normal ]]; then
    if awk '/rule --add/ {armed=1} /post Command/ {if (!armed) exit 1; posted=1} /window --focus 42/ {focused=1} /window 42 --opacity/ {if (!posted || !focused) exit 1; revealed=1} END {if (!revealed) exit 1}' "$TEMP_DIR/new-window.log"; then
      pass "window hides before creation and reveals after focus"
    else
      fail "window hides before creation and reveals after focus" "arm, post, focus, reveal" "$(cat "$TEMP_DIR/new-window.log")"
    fi
  fi
  if [[ "$scenario" == already-placed ]]; then
    assert_not_contains "$TEMP_DIR/new-window.log" 'window 42 --space' "creation-time placement avoids a second move"
  fi
done

# Empty-space cleanup deletes high indices first while keeping one occupied space.
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == '-m query --spaces' ]]; then
  printf '%s\n' "$FAKE_SPACES_JSON"
elif [[ "$*" == *'--destroy' ]]; then
  printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG"
else
  exit 0
fi
EOF
chmod +x "$FAKE_BIN/yabai"
: >"$TEMP_DIR/close.log"
PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/close.log" \
  FAKE_SPACES_JSON='[{"index":1,"windows":[10]},{"index":2,"windows":[]},{"index":3,"windows":[]}]' \
  "$MODULE_DIR/bin/close-empty-spaces" >/dev/null
if [[ "$(cat "$TEMP_DIR/close.log")" == $'-m space 3 --destroy\n-m space 2 --destroy' ]]; then
  pass "empty-space cleanup destroys from highest index downward"
else
  fail "empty-space cleanup destroys from highest index downward" "3 then 2" "$(cat "$TEMP_DIR/close.log")"
fi
: >"$TEMP_DIR/close.log"
PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/close.log" \
  FAKE_SPACES_JSON='[{"index":1,"windows":[]},{"index":2,"windows":[]}]' \
  "$MODULE_DIR/bin/close-empty-spaces" >/dev/null
if [[ ! -s "$TEMP_DIR/close.log" ]]; then pass "empty-space cleanup refuses to remove every space"; else fail "empty-space cleanup refuses to remove every space" "no destroy calls" "$(cat "$TEMP_DIR/close.log")"; fi

# Legacy bookmarks keep their existing state schema and public notification adapter.
BOOKMARK_HOME="$TEMP_DIR/bookmark-home"
mkdir -p "$BOOKMARK_HOME/.config/skhd"
cat >"$BOOKMARK_HOME/.config/skhd/notify.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  '-m query --spaces --space') printf '%s\n' '{"uuid":"space-a","label":"browser"}' ;;
  *) printf '%s\n' "$*" >>"$SPACE_DISPLAY_LOG" ;;
esac
EOF
chmod +x "$BOOKMARK_HOME/.config/skhd/notify.sh" "$FAKE_BIN/yabai"
: >"$TEMP_DIR/bookmark.log"
HOME="$BOOKMARK_HOME" PATH="$FAKE_BIN:$PATH" SPACE_DISPLAY_LOG="$TEMP_DIR/bookmark.log" \
  "$MODULE_DIR/bin/bookmarks-store" set 2
if jq -e '.["2"] == "space-a"' "$BOOKMARK_HOME/.config/yabai/space-bookmarks.json" >/dev/null \
  && grep -Fq -- '-m space --label 📌2 browser' "$TEMP_DIR/bookmark.log"; then
  pass "legacy bookmarks preserve UUID state and pin label"
else
  fail "legacy bookmarks preserve UUID state and pin label" "slot 2 and pin label" "$(cat "$TEMP_DIR/bookmark.log")"
fi

# Reset uses the Brewfile formula and delegates SA setup instead of embedding a version/tap.
cat >"$TEMP_DIR/Brewfile" <<'EOF'
tap "asmvik/formulae"
brew "asmvik/formulae/yabai"
EOF
cat >"$FAKE_BIN/brew" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$RESET_BREW_LOG"
EOF
cat >"$FAKE_BIN/yabai" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$RESET_YABAI_LOG"
EOF
cat >"$FAKE_BIN/setup-yabai-sa" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$YABAI_BIN" >>"$RESET_SETUP_LOG"
EOF
cat >"$FAKE_BIN/sudo" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$FAKE_BIN/brew" "$FAKE_BIN/yabai" "$FAKE_BIN/setup-yabai-sa" "$FAKE_BIN/sudo"
: >"$TEMP_DIR/brew.log"; : >"$TEMP_DIR/reset-yabai.log"; : >"$TEMP_DIR/setup.log"
PATH="$FAKE_BIN:$PATH" DOTFILES_BREWFILE="$TEMP_DIR/Brewfile" BREW_BIN="$FAKE_BIN/brew" \
  YABAI_BIN="$FAKE_BIN/yabai" YABAI_BIN_AFTER_INSTALL="$FAKE_BIN/yabai" SETUP_YABAI_SA_BIN="$FAKE_BIN/setup-yabai-sa" \
  RESET_BREW_LOG="$TEMP_DIR/brew.log" RESET_YABAI_LOG="$TEMP_DIR/reset-yabai.log" RESET_SETUP_LOG="$TEMP_DIR/setup.log" \
  "$MODULE_DIR/bin/reset-yabai"
if grep -Fxq 'install asmvik/formulae/yabai' "$TEMP_DIR/brew.log" \
  && grep -Fxq 'pin yabai' "$TEMP_DIR/brew.log" \
  && grep -Fxq "$FAKE_BIN/yabai" "$TEMP_DIR/setup.log"; then
  pass "reset-yabai follows Brewfile authority and delegates SA setup"
else
  fail "reset-yabai follows Brewfile authority and delegates SA setup" "Brewfile formula, pin, delegated binary" "$(cat "$TEMP_DIR/brew.log")"
fi
assert_not_contains "$MODULE_DIR/bin/reset-yabai" '7.1.16' "reset-yabai removes the hard-coded version"
assert_not_contains "$MODULE_DIR/bin/reset-yabai" 'adhipkashyap/yabai-versions' "reset-yabai removes the custom tap"
assert_contains "$MODULE_DIR/bin/setup-yabai-sa" 'sha256:$YABAI_SHA256' "SA setup remains checksum-scoped"

if render_profile true; then pass "enabled profile renders in a cold home"; else fail "enabled profile renders in a cold home" "successful apply" "apply failed"; fi
for path in bin/bookmarks bin/setup-yabai-sa bin/reset-yabai .config/yabai/bookmarks .config/yabai/create-space .config/yabai/close_empty_spaces.sh .config/yabai/display-move; do
  assert_executable "$DESTINATION/$path" "enabled profile installs $path"
done
assert_contains "$DESTINATION/.skhdrc" 'display-move prev' "enabled profile preserves previous-display binding"
assert_contains "$DESTINATION/.skhdrc" 'create-space auto' "enabled profile preserves Option+n"
assert_contains "$DESTINATION/.skhdrc" 'cmd + alt - n : ~/.config/yabai/create-space new-window' "enabled profile renders Command+Option+n"
assert_contains "$DESTINATION/.skhdrc" 'cmd - n : ~/.config/yabai/create-space current-window' "enabled profile renders Command+n"
assert_contains "$DESTINATION/.skhdrc" 'close_empty_spaces.sh' "enabled profile preserves Option+k"
assert_contains "$DESTINATION/.yabairc" 'yabai --load-sa' "enabled profile loads the scripting addition"
assert_contains "$DESTINATION/.yabairc" 'space_display_load_sa event=dock_did_restart' "enabled profile reloads SA after Dock restart"
assert_contains "$DESTINATION/.yabairc" 'space 1 --label "browser"' "enabled profile preserves browser label"
assert_contains "$DESTINATION/.yabairc" 'space 4 --label "empty"' "enabled profile preserves empty label"

if render_profile false; then pass "disabled profile re-renders in the same cold home"; else fail "disabled profile re-renders in the same cold home" "successful apply" "apply failed"; fi
for path in bin/bookmarks bin/setup-yabai-sa bin/reset-yabai .config/yabai/bookmarks .config/yabai/create-space .config/yabai/close_empty_spaces.sh .config/yabai/display-move; do
  assert_absent "$DESTINATION/$path" "disabled profile removes $path"
done
assert_not_contains "$DESTINATION/.skhdrc" 'display-move prev' "disabled profile removes display bindings"
assert_not_contains "$DESTINATION/.skhdrc" 'create-space auto' "disabled profile removes create binding"
assert_not_contains "$DESTINATION/.skhdrc" 'create-space new-window' "disabled profile removes new-window binding"
assert_not_contains "$DESTINATION/.yabairc" 'signal --add label=space_display_load_sa' "disabled profile removes SA signal registration"
assert_not_contains "$DESTINATION/.yabairc" 'space 1 --label "browser"' "disabled profile removes fixed labels"
assert_contains "$DESTINATION/.yabairc" 'signal --remove "space_display_load_sa"' "disabled profile cleans the prior SA signal"
assert_contains "$DESTINATION/.yabairc" 'BORDER_WIDTH=4.0' "disabled profile preserves appearance"
assert_contains "$DESTINATION/.yabairc" 'yabai -m config layout                       bsp' "disabled profile preserves window layout"

REMOVAL_SOURCE="$TEMP_DIR/removal-source"; REMOVAL_HOME="$TEMP_DIR/removal-home"
mkdir -p "$REMOVAL_SOURCE" "$REMOVAL_HOME"
cp -R "$DOTFILES_DIR/home" "$REMOVAL_SOURCE/home"
cp -R "$DOTFILES_DIR/modules" "$REMOVAL_SOURCE/modules"
cp "$DOTFILES_DIR/.chezmoiroot" "$REMOVAL_SOURCE/.chezmoiroot"
cp "$DOTFILES_DIR/"*.md "$REMOVAL_SOURCE/"
rm -rf "$REMOVAL_SOURCE/modules/space-display"
if chezmoi -S "$REMOVAL_SOURCE" -D "$REMOVAL_HOME" --persistent-state "$TEMP_DIR/removal-state.db" \
  --override-data '{"modules":{"spaceDisplay":{"enabled":false}}}' apply --exclude=scripts,externals --force >"$TEMP_DIR/removal.log" 2>&1; then
  pass "parent renders after the disabled module folder is removed"
else
  fail "parent renders after the disabled module folder is removed" "successful render" "$(cat "$TEMP_DIR/removal.log")"
fi
assert_absent "$REMOVAL_HOME/.config/yabai/create-space" "physical removal leaves no create helper"
assert_contains "$REMOVAL_HOME/.yabairc" 'BORDER_WIDTH=4.0' "physical removal preserves appearance"
assert_contains "$REMOVAL_HOME/.skhdrc" 'snap_window.sh left' "physical removal preserves window layout bindings"

printf '\n================================\nResults: %s passed, %s failed\n================================\n' "$PASSED" "$FAILED"
exit "$FAILED"
