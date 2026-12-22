# Dotfiles

Personal macOS setup managed with [chezmoi](https://www.chezmoi.io/).

## Personal 1.0 goal

The goal is to reproduce my everyday setup on a fresh Mac from this checkout.
Use [Setup](#setup) for the personal environment. Before calling it portable,
verify these steps on a clean account and record the macOS version and CPU.

- Start with a clean home directory and no GitHub SSH key. Verify the five
  public utilities install at their pinned revisions over HTTPS.
- Run `./bootstrap.sh`, complete the prompted macOS approvals, and check which
  window actions require the additional yabai scripting addition setup.
- Log out and back in. Check Ghostty, the tmux session template, Neovim,
  app switching, window movement, and scratchpads.
- Reapply with `./install.sh`. Check that local secrets and existing sessions
  survive and that services and shortcuts still work.

The [qutebrowser integration](modules/qutebrowser/README.md) and private
Raycast extension are optional. Existing installations are preserved.

## Optional distribution paths

Public packaging, signing, and notarization belong to the separate native app
release process. They do not gate personal setup.
Build the development prerelease with `make build-app` or `./bootstrap.sh --app`.
It manages executable utility packages, settings, shortcuts, and launchd services
without applying this personal setup. See [Native app](NATIVE_APP.md),
[Extension authoring](EXTENSION_AUTHORING.md), and [release readiness](RELEASE_READINESS.md).
For all desktop and terminal utilities, review `./bootstrap --consumer --plan`
and [Consumer setup](CONSUMER_SETUP.md). The consumer profile uses public HTTPS
utility sources; agents and work applications are opt-in. Original project code
uses [Apache-2.0](LICENSE); third-party terms remain in
[distribution notices](THIRD_PARTY_NOTICES.md).
The commands under Setup below still install the author's personal environment.

## Layout

`.chezmoiroot` points chezmoi at `home/`, which declares the desired state of
`$HOME`. The repository-level `nvim/` directory is linked into
`~/.config/nvim` so edits remain live in the checkout.

```text
home/
├── .chezmoidata.toml                 # VSCodium, Chrome, and external project inventory
├── .chezmoiexternal.toml.tmpl        # External git repositories
├── .chezmoiscripts/                  # Apply hooks and one-time setup scripts
├── bin/                              # Helper commands installed into ~/bin
├── Library/Application Support/VSCodium/User/  # VSCodium settings
├── dot_agents/                       # Shared personal agent instructions, skills, and docs
├── dot_claude/                       # Claude Code bridge to shared agent instructions
├── dot_codex/                        # Codex bridge to shared agent instructions
├── dot_config/
│   ├── opencode/                     # OpenCode bridge to shared agent instructions
│   ├── symlink_nvim.tmpl              # ~/.config/nvim -> repository nvim/
│   ├── karabiner/                     # Caps Lock and Right Control leader configuration
│   ├── sesh/                          # Session picker configuration
│   ├── skhd/                         # skhd helper scripts
│   ├── yabai/                        # stable bridges to modular yabai helpers
│   ├── yazi/                         # Yazi configuration
│   ├── tmux/                         # tmux configuration and command catalog
│   └── zsh/                          # zsh support files
├── dot_skhdrc
├── dot_yabairc
├── dot_tmux.conf
└── dot_zshrc

nvim/                                 # Neovim configuration linked into ~/.config
```

## Setup

Keep the checkout in a permanent directory such as `~/dotfiles`. Several
installed commands and Neovim reference the source. Review the
[portability audit](PORTABILITY_AUDIT.md) and run from the checkout

```bash
./bootstrap.sh
```

`bootstrap.sh` installs Homebrew dependencies from `Brewfile`, including Bun,
Python, Tuxedo, the Codex CLI, and the desktop app; applies this repository with
`./install.sh`; clones and pins the declared utility projects below
`~/projects`; installs the declared tmux plugins and searchable command catalog; builds the
shortcut guide; installs Browser Use CLI and its shared agent skill; and starts
the yabai and skhd launch services.

Browser Use CLI gives Codex CLI browser control through its agent skill. Use
`~/bin/browser-use-helium` to attach to the running Helium session; the wrapper
reads Helium's current DevTools endpoint and leaves tab titles unchanged. Browser
Use can work in background tabs without bringing Helium forward. First enable
remote debugging in
`helium://inspect/#remote-debugging` and approve Helium's macOS prompt if shown.
Local browser access does not require a Browser Use cloud account. See the
[Browser Use CLI guide](https://docs.browser-use.com/open-source/browser-use-cli).

A real `./install.sh` or `make install` reloads the active tmux server and sends
Ghostty's configuration-reload signal to every running Ghostty process,
including the scratchpad instance. Shortcut edits therefore take effect after
install without manually pressing `Cmd+Shift+,`.

The managed Starship prompt uses a cyan directory, purple Git branch, and labeled
Git status counts. Failed commands show their exit code, commands taking at least
two seconds show their duration, and runtime versions appear in relevant projects.
`home/dot_config/starship.toml` is installed by the same bootstrap/apply path;
prompt edits take effect at the next shell prompt.

On another Mac, clone to the path used by the scratchpad workflow and run the
same bootstrap:

```bash
git clone git@github.com:adhipk/dotfiles.git ~/dotfiles
cd ~/dotfiles
./bootstrap.sh
```

A bare `chezmoi init --apply` only applies source state; it does not install the
Homebrew packages or run the native build and service-start phases above.

Two macOS approvals cannot be automated safely on a new client:

- Grant Accessibility to yabai, skhd, and Ghostty, then approve Karabiner's
  DriverKit extension and Input Monitoring access.
- Follow yabai's documented SIP setup, reboot, and run `setup-yabai-sa`. The
  helper installs a checksum-scoped sudoers rule for the current yabai binary,
  loads the scripting addition, and restarts the service.

Review and apply local changes with:

```bash
chezmoi -S "$PWD" diff
chezmoi -S "$PWD" apply
```

After the repository is installed in chezmoi's default source directory, the
normal update command is:

```bash
chezmoi update -v
```

## Extensions and External Projects

Declare VSCodium extension IDs, Chrome extension repositories, and reusable
external project repositories in
`home/.chezmoidata.toml`.

VSCodium extensions are installed through the `codium` CLI whenever the declared
list changes. Extra locally installed extensions are left alone.

Chrome extension source repositories are cloned into
`~/.local/share/chrome-extensions/` as chezmoi `git-repo` externals. They are
built locally during bootstrap and rebuilt when their Git revision changes.
Nothing is published. For unpacked extensions such as `gemma-gem`, enable
developer mode in `chrome://extensions` and load:

```text
~/.local/share/chrome-extensions/gemma-gem/.output/chrome-mv3-dev
```

Chrome requires this unpacked-extension approval in the browser.

Reusable scripts and apps that have grown beyond dotfile snippets are declared
as `externalProjects`. Chezmoi clones each project to its declared path as a
`git-repo` external. During bootstrap, the generic external-project hook checks
required executables, runs the declared setup commands when the Git revision
changes, and reruns setup if declared generated paths are missing.

Five reusable command projects are pinned to immutable Git commits and cloned
under `~/projects`:

- [`kittentts-cli`](https://github.com/adhipk/kittentts-cli) provides `kit` and
  `kit-watch`.
- [`tuxedo-project-todo`](https://github.com/adhipk/tuxedo-project-todo)
  provides `todo` and ChezMoi's `chezmoi-todo` dispatch command.
- [`macos-default-apps`](https://github.com/adhipk/macos-default-apps) provides
  `default-apps`.
- [`gh-create-repo`](https://github.com/adhipk/gh-create-repo) provides
  `gh-create-repo`.
- [`unescape-cli`](https://github.com/adhipk/unescape-cli) provides
  `unescape-buffer` and `unescape-string`.

Those repositories own command behavior, tests, releases, and standalone
install/uninstall scripts. The dotfiles modules own only the conditional
`~/bin` symlinks, catalog metadata, and parent lifecycle tests. Bootstrap does
not run the utility installers or create a second installed copy. Disabling a
module or removing the whole dotfiles application unlinks the managed commands
while preserving the useful project checkouts.

The private Lucide Excalidraw Raycast extension is skipped on a new Mac.
With GitHub SSH access, opt in using `DOTFILES_PRIVATE_PROJECTS=1 ./install.sh`
after bootstrap. Existing checkouts continue to receive updates, commit pins
and build steps automatically at the following location.

```text
~/.local/share/raycast-extensions/raycast-lucide-excalidraw
```

## Modules and Control Center

Feature slices live under `modules/<id>/` with one manifest, configuration
contributions, state/removal contract, and focused tests. Most modules own their
implementation directly; external utility modules instead own only a narrow
path adapter to a pinned project checkout. Thin templates under `home/` are the
only parent adapters. `dotfiles-module` is the public lifecycle API for status,
plans, enable, disable, uninstall, and purge; `dotfiles-uninstall` plans and
executes backed-up whole-system removal.

The native macOS manager is launched with:

```bash
dotfiles-control-center
```

It invokes those existing JSON CLIs with explicit argument arrays. It does not
edit YAML directly or run a separate web server. Its Modules view previews and
executes lifecycle plans, Dependencies centralizes status/update checks and
snapshot previews, and System Uninstall exposes the backup ledger and restore
command behind exact confirmation.

Dependency declarations remain with Homebrew, ChezMoi, TPM, Yazi, Neovim, and
VSCodium. `dotfiles-deps` aggregates them centrally; immutable Git pins live in
standard ChezMoi TOML data and are enforced only through the explicit safe pin
action:

```bash
dotfiles-deps status
dotfiles-deps check
dotfiles-deps pins check
dotfiles-deps pins apply
```

The generated shortcut catalog is checked in at
[`modules/shortcut-guide/generated/shortcuts.md`](modules/shortcut-guide/generated/shortcuts.md).
Run `make shortcuts-update` after shortcut changes and `make shortcuts-check`
in validation.

## One-Time Setup

Add idempotent setup scripts under `home/.chezmoiscripts/` using chezmoi's
`run_once_` naming convention:

```text
home/.chezmoiscripts/run_once_after_setup-example.sh
```

Use `run_onchange_` when a script should run again after its contents change.

## Agent Defaults

Personal agent behavior is checked in under `home/dot_agents/`, which chezmoi
applies to `~/.agents/`. Use `home/dot_agents/skills/` for personal Codex
skills and `home/dot_agents/docs/` for centralized agent-readable
documentation. Managed symlinks expose the same `AGENTS.md` as Codex's
`~/.codex/AGENTS.md`, Claude Code's `~/.claude/CLAUDE.md`, and OpenCode's
`~/.config/opencode/AGENTS.md`, so every installed agent receives one policy.
The global `$todo` skill maps `@todo` requests into repo-targeted dependency
graphs and durable agent handoffs. The managed OpenCode configuration uses the
same shared task policy and removes the former Todoist-specific task prompt.

## Canonical Tasks

Todo.txt is the task system of record. Every repository and agent shares
`~/.agents/tasks/todo.txt`, `done.txt`, `handoffs/`, and one write lock. The
managed `todo` command from the pinned `tuxedo-project-todo` checkout resolves
that store independently of the caller's working directory; running it without
arguments opens Tuxedo on the global queue.

Long-running Tuxedo views and read-only commands do not hold the agent mutation
lock; only short one-shot writes are serialized. The managed
`~/.config/git/ignore` excludes legacy repo-local `todo.txt`, `done.txt`,
`handoffs/`, and `.agent-write-lock/` state machine-wide, so repositories do
not need task-specific ignore rules.

```bash
todo
todo ls --json
todo add "(B) $(date +%F) Describe the outcome +project @agent id:$(uuidgen) owner:codex repo:$PWD status:ready"
todo task-status UUID running
todo handoff get UUID
todo task-done UUID
```

Tuxedo does not auto-archive completed entries. Use `todo archive` explicitly
when you want to move completed lines to `done.txt`. Stable-ID wrapper commands
avoid leaking physical todo.txt line numbers into concurrent agent workflows.
An `@todo` request uses the global `$todo` skill to add a shared `flow:`, infer
`depends:` edges, run ready agents, and copy each completed handoff into its
dependents. Tmux-accessible apps still inherit the session's working directory
unless another root is requested explicitly.

## Shell Secrets

`~/.zshrc` sources `~/.zshrc.secrets` when present. Keep machine-specific
values and tokens there. `zshrc.secrets.example` is the repository template.

## Commands

See [COMMANDS.md](COMMANDS.md) for the complete command, script, utility, and
shortcut reference.

```bash
make test
make diff
make apply
make apply-debug
make watch
make reload
dotfiles-control-center
dotfiles-module status
dotfiles-deps status
shortcut-catalog check
man-me
man-me hotkeys
default-apps
default-apps list
default-apps get .md
default-apps set .md Obsidian
default-apps set https: Safari
default-apps --help
```

`man-me` prints a generated, categorized reference from `man-me:` comments in
command sources and parent-owned adapter catalogs; pass a query such as
`man-me hotkeys` to search across related commands, paths, usage, and tags.
`default-apps` prints macOS handlers and changes extension or URL-scheme
defaults. The app argument may be an application name, application path, or
bundle ID.

## Keyboard Shortcuts

- tap `caps lock`: Escape
- hold `caps lock`: emit the currently reserved Hyper chord (`ctrl + opt + cmd`); no active shortcuts consume it
- Option-centered chords are the sparse global layer for app focus plus macOS window, space, HUD, and reload actions
- Left Command remains application-local; Ghostty uses `cmd + backtick/1/2/3` to cycle terminal/Codex/Neovim/Tuxedo tmux windows by type and `cmd + b` / `cmd + shift + b` for Yazi views
- Right Command is a deliberately small Ghostty-only maintenance layer: `right cmd + d` duplicates the current typed tmux window, `right cmd + r` renames it, `right cmd + s` opens sesh, `right cmd + space` searches tmux commands in Telescope, and `right cmd + h` opens the vanilla-tmux agent hub with repository groups, attention state, pane preview, and explicit replies; the same right-side chords pass through in other apps, and sided Option is reserved
- Control is the terminal layer: `ctrl + 0/1/2/3` cycles typed windows, `ctrl + shift + 0/1/2/3` creates them, and `ctrl + a` enters tmux's prefix namespace
- outside Ghostty, tap `right control` to open a transient Vim layer for the active text input: `h/j/k/l` move by character/line, `b/w/e` by word, `0/$` to line bounds, `g/G` to document bounds, and `{`/`}` by paragraph; supported Shift-modified motions select text, while Escape, an unrelated key, or the timeout exits the layer
- Fn owns the dotfiles scratchpad on comma, the floating session manager on `p`, and dynamic open tmux window slots on `1..9`; native macOS screenshot chords remain on `cmd + shift + 3/4`
- `alt + n`: create and focus a space, moving the focused non-scratchpad window there only when the current space has another non-scratchpad window
- `cmd + alt + n`: run the active app's normal `cmd + n`, then move the new window to a newly created space
- `alt + backtick`: focus non-scratchpad Ghostty windows, skipping task windows titled like `nvim`, `vim`, `codex`, `claude`, or Codex's `Action Required` status
- `alt + 1..4`: focus browser, editor, Teams, or Slack; entering an app restores
  its most-recent window, while repeated presses select and promote its
  least-recently-used eligible window
- normal Ghostty windows use a transparent background and keep their tmux-colored JankyBorder; scratchpads are borderless, opaque black panels with balanced terminal padding, rounded corners, and a native shadow
- ordinary new tmux sessions start with `terminal` at `0`, `codex` at `1`, `nvim` at `2`, and `tuxedo` at `3`; command sessions and managed `hs-*` sessions are left unchanged
- `ctrl + 0/1/2/3` in tmux cycles windows by `terminal`/`codex`/`nvim`/`tuxedo` type; `ctrl + shift + 0/1/2/3` creates that type in the current pane's directory and switches to it, while `ctrl + 4..9` remains direct index switching
- `ctrl + a`, then `space`, opens the real Neovim Telescope UI over live tmux bindings and the curated session/window/pane, saved-state, and React-like workspace actions; search matches descriptions, shortcuts, and actual tmux command text
- `ctrl + a`, then `g`, or `right cmd + h`, opens the persistent `hub` tmux session: its live Neovim dashboard starts with a compact project, agent, todo, and stale-session overview; complete inventories remain available through searchable drilldowns
- tap `right control` in Ghostty for the same tmux prefix as `ctrl + a`; then press `s` for Sesh or `space` for Telescope command search (holding Right Control still behaves as Control, matching the global Vim leader behavior outside Ghostty)
- `ctrl + a`, then `L`, and the searchable `Sessions › Last` action use tmux's per-client history; closing a session keeps the client inside tmux and selects a surviving session instead of detaching
- `tmux-workspace open project --root DIR` builds the managed `.tmux.tsx` project layout; applying it again preserves running panes, while `repair --yes` rebuilds only drifted managed windows and `--adopt` is required before taking over a same-named unmanaged session
- the minimal tmux bar stays at the bottom and centers labels resolved from each active pane's real foreground process (`~` for a bare shell, with generic Node/Bun/Python launchers unwrapped to the CLI they run); a twelve-color Catppuccin rotation distinguishes window indices and bold marks the current one; its left label substitutes the active folder for generated numeric sessions and omits redundant `session · folder` pairs; normal focused Ghostty borders keep the session accent while scratchpads suppress their border; `Ctrl-a ,` renames a tab and starts Codex renames from its pane title
- `right cmd + d` or Command Center > Windows > Duplicate creates another typed terminal/Codex/Neovim/Tuxedo window in the active pane's directory, gives it a readable numeric suffix, and keeps type cycling intact
- `fn + comma`: open the black terminal scratchpad and switch to the `dotfiles` tmux session with `terminal`, `codex`, `nvim`, and `tuxedo` windows
- `fn + p`: open the black session-manager scratchpad with the high-level operations overview and a terminal window; use `a`/`t`/`s` for full inventories, `x` for one confirmed close, or `X` to mark and close several stale sessions
- `fn + 1..9`: focus open normal tmux Ghostty windows in creation order; detached persistent sessions, scratchpads, and non-tmux terminal windows are skipped
- `fn + tab`: cycle forward through those same open tmux windows and wrap after the last
- `fn + shift + 1/2/3/4`: save full screen, copy full screen, save a selection, or copy a selection using the native macOS screenshot flow
- `option + shift + arrows` or `option + shift + h/j/k/u` resizes the current macOS window; `option + shift + [` / `]` moves it between displays
- The disabled Projects module owns ProjectDeck and the project-context CLI; `modules/projects/bin/projects` and `make build-projectdeck` remain available for explicit experiments without installing global commands
- broader tmux lifecycle actions stay discoverable under `ctrl + a` and `ctrl + a`, then `space`, rather than occupying Hyper
- shell and tmux session selectors now open sesh's built-in picker instead of maintaining separate `fzf` pipelines; chezmoi installs the shared picker configuration at `~/.config/sesh/sesh.toml`
- `modules/tmux-sessions` owns those selectors, declarative layouts, per-client session lifecycle, and Resurrect/Continuum persistence as one disable-safe and physically removable feature slice
- `alt + shift + backtick`: create a new Ghostty window on the focused space
- `alt + r`: restart yabai and skhd
- `alt + /`: open the interactive shortcut guide without activating away from the current app; press a bare key to find every shortcut ending in it. Use `Option+Up/Down` to browse, `Option+Left/Right` for categories, `Option+F/P` for text/key search, `Option+C` to clear, and `Esc` to close

Experimental hyper bindings, including hyperspace session slots and the
Spotlight scratchpad shortcut, are parked in
`modules/hyperspace/targets/hyperspace.skhdrc` and are not loaded by default.
