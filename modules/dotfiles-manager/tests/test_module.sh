#!/usr/bin/env bash

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
MODULE_DIR="$(dirname "$TEST_DIR")"
DOTFILES_DIR="$(cd "$MODULE_DIR/../.." && pwd)"
MANAGER="$MODULE_DIR/bin/dotfiles-manager"
UI="$MODULE_DIR/bin/dotfiles-manager-ui"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-manager-test.XXXXXX")"
ACTIONS_FILE="$TEMP_ROOT/actions"
PASSED=0
FAILED=0

cleanup() {
  rm -rf "$TEMP_ROOT"
}
trap cleanup EXIT

pass() {
  printf '  ✓ %s\n' "$1"
  PASSED=$((PASSED + 1))
}

fail() {
  printf '  ✗ %s\n    Expected: %s\n    Actual:   %s\n' "$1" "$2" "$3"
  FAILED=$((FAILED + 1))
}

assert_file() {
  if [[ -f "$1" ]]; then pass "$2"; else fail "$2" "$1" "missing"; fi
}

assert_executable() {
  if [[ -x "$1" ]]; then pass "$2"; else fail "$2" "executable $1" "missing or not executable"; fi
}

assert_contains() {
  if grep -Fq -- "$2" "$1"; then pass "$3"; else fail "$3" "text containing $2" "$1"; fi
}

assert_action() {
  if grep -Fqx -- "$1" "$ACTIONS_FILE"; then pass "$2"; else fail "$2" "$1" "$(cat "$ACTIONS_FILE")"; fi
}

assert_no_action_fragment() {
  if grep -Fq -- "$1" "$ACTIONS_FILE"; then fail "$2" "no action containing $1" "$(cat "$ACTIONS_FILE")"; else pass "$2"; fi
}

printf '%s\n' '================================'
printf '%s\n' 'Dotfiles Manager Module Tests'
printf '%s\n' '================================'

assert_file "$MODULE_DIR/module.yaml" "module manifest exists"
assert_executable "$MANAGER" "module owns the manager command"
assert_executable "$UI" "module owns the Textual control panel"
assert_file "$UI.lock" "module pins the control panel dependencies"
assert_file "$MODULE_DIR/assets/theme.example.tcss" "module owns the editable theme example"
assert_file "$MODULE_DIR/targets/skhdrc.tmpl" "module owns Fn+Comma"
assert_file "$MODULE_DIR/targets/yabairc.tmpl" "module owns its scratchpad rule"

if yq -e '.id == "dotfiles-manager" and .dataKey == "modules.dotfilesManager"' \
    "$MODULE_DIR/module.yaml" >/dev/null 2>&1 \
  && yq -e '.requires.executables[] | select(. == "uv")' \
    "$MODULE_DIR/module.yaml" >/dev/null 2>&1 \
  && yq -e '.optional.executables[] | select(. == "scratchpads")' \
    "$MODULE_DIR/module.yaml" >/dev/null 2>&1 \
  && yq -e '.state.preserved[] | select(. == "~/.config/dotfiles-manager/theme.tcss")' \
    "$MODULE_DIR/module.yaml" >/dev/null 2>&1; then
  pass "manifest declares the human-first UI boundary"
else
  fail "manifest declares the human-first UI boundary" "uv required, scratchpads optional, theme preserved" "$(cat "$MODULE_DIR/module.yaml")"
fi

assert_contains "$DOTFILES_DIR/home/dot_skhdrc.tmpl" \
  'includeTemplate "../modules/dotfiles-manager/targets/skhdrc.tmpl"' \
  "parent mounts one manager hotkey contribution"
assert_contains "$DOTFILES_DIR/home/dot_yabairc.tmpl" \
  'includeTemplate "../modules/dotfiles-manager/targets/yabairc.tmpl"' \
  "parent mounts one manager window-rule contribution"
assert_contains "$MANAGER" 'scratchpads_bin" open command' \
  "manager depends only on the public scratchpad transport"
if bash -n "$MANAGER"; then
  pass "manager shell entrypoint parses"
else
  fail "manager shell entrypoint parses" "valid Bash" "syntax error"
fi

if "$UI" --self-test >/dev/null; then
  pass "Textual control panel passes headless interaction tests"
else
  fail "Textual control panel passes headless interaction tests" "successful self-test" "failed"
fi

# Exercise the public launch contract without touching desktop windows.
source "$MANAGER"
root="$TEMP_ROOT/root with spaces"
mkdir -p "$root" "$TEMP_ROOT/bin"
root="$(cd "$root" && pwd -P)"
manager_command="/tmp/manager with spaces"
scratchpads_bin="$TEMP_ROOT/bin/scratchpads"
export ACTIONS_FILE
cat > "$scratchpads_bin" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$ACTIONS_FILE"
MOCK
chmod +x "$scratchpads_bin"
open_manager
expected=$(printf '%s\n' open command dotfiles_manager codex "$root" '/tmp/manager\ with\ spaces agent')
if [[ "$(cat "$ACTIONS_FILE")" == "$expected" ]]; then
  pass "manager opens a direct agent command with a safely quoted path"
else
  fail "direct floating agent launch" "$expected" "$(cat "$ACTIONS_FILE")"
fi
cat > "$TEMP_ROOT/bin/codex" <<'MOCK'
#!/usr/bin/env bash
pwd -P > "$ACTIONS_FILE"
printf '%s\n' "$#" >> "$ACTIONS_FILE"
MOCK
cat > "$TEMP_ROOT/bin/tmux" <<'MOCK'
#!/usr/bin/env bash
exit 99
MOCK
chmod +x "$TEMP_ROOT/bin/codex" "$TEMP_ROOT/bin/tmux"
if (PATH="$TEMP_ROOT/bin:$PATH"; run_agent) && [[ "$(cat "$ACTIONS_FILE")" == "$(printf '%s\n0' "$root")" ]]; then
  pass "agent runs Codex in the repository without invoking tmux"
else
  fail "direct Codex execution" "$root and zero arguments" "$(cat "$ACTIONS_FILE")"
fi

# Validate the optional parent boundary: disabling and physically removing the
# child folder must leave unrelated scratchpad behavior renderable.
REMOVAL_SOURCE="$TEMP_ROOT/removal-source"
REMOVAL_HOME="$TEMP_ROOT/removal-home"
mkdir -p "$REMOVAL_SOURCE" "$REMOVAL_HOME"
cp -R "$DOTFILES_DIR/home" "$REMOVAL_SOURCE/home"
cp -R "$DOTFILES_DIR/modules" "$REMOVAL_SOURCE/modules"
cp "$DOTFILES_DIR/.chezmoiroot" "$REMOVAL_SOURCE/.chezmoiroot"
[[ ! -f "$DOTFILES_DIR/MODULE_PLATFORM.md" ]] || cp "$DOTFILES_DIR/MODULE_PLATFORM.md" "$REMOVAL_SOURCE/MODULE_PLATFORM.md"
rm -rf "$REMOVAL_SOURCE/modules/dotfiles-manager"
if chezmoi -S "$REMOVAL_SOURCE" -D "$REMOVAL_HOME" \
    --override-data '{"modules":{"dotfilesManager":{"enabled":false}}}' \
    apply --exclude=scripts,externals --force >/dev/null; then
  pass "parent renders after the disabled manager folder is removed"
else
  fail "parent renders after the disabled manager folder is removed" "successful cold render" "render failed"
fi
if grep -Fq 'fn - p : ~/bin/scratchpads open sessions' "$REMOVAL_HOME/.skhdrc"; then
  pass "removing the manager preserves the generic session scratchpad"
else
  fail "removing the manager preserves the generic session scratchpad" "Fn+P scratchpad binding" "missing"
fi
if ! grep -Fq 'dotfiles-manager open' "$REMOVAL_HOME/.skhdrc"; then
  pass "removing the manager removes only its own hotkey"
else
  fail "removing the manager removes only its own hotkey" "no manager hotkey" "binding remains"
fi

printf '\n================================\n'
printf 'Results: %d passed, %d failed\n' "$PASSED" "$FAILED"
printf '%s\n' '================================'

if [[ "$FAILED" -gt 0 ]]; then
  exit 1
fi
