# Personal setup audit · 2026-12-22

Started from `c423ace` on Apple Silicon and updated after the first portability changes. The goal is the [personal setup checklist](README.md#personal-10-goal).
This is a snapshot of configuration, installed files and running processes. It cannot establish how often a feature is used.

## What a new Mac gets

1. [Personal bootstrap](bootstrap.sh) installs Homebrew if needed, grants formula-specific trust when supported and requests 30 formulae and 9 casks from the [Brewfile](Brewfile).
2. [Install](install.sh) applies [chezmoi](home/.chezmoiexternal.toml.tmpl). The [hooks](home/.chezmoiscripts) handle Git pins, Chrome and optional Raycast builds, VSCodium extensions, Yazi packages, timer and clipboard setup, and migration of the old Awrit link.
3. Install provisions TPM plugins and the tmux command catalog, reloads running tmux and Ghostty, and builds the shortcut guide. Bootstrap installs Browser Use and its agent skill, checks the manager UI, and attempts to start yabai and skhd.
4. macOS permissions, account sign-ins and the additional yabai setup remain manual. A successful installer exit alone cannot verify desktop behavior.

The [consumer profile](scripts/consumer-setup.py) prepares modified source with HTTPS utility URLs and omits personal integrations. The standalone app build is independent. Neither tests the full personal path.

## First pass

| Area | Changes | Remaining verification |
| --- | --- | --- |
| [Personal sources](home/.chezmoidata.toml) | Fetched all five exact public utility pins anonymously over HTTPS. The private Raycast project now requires explicit opt-in or an existing checkout. | Verify the first authenticated Raycast install separately. Public URL changes do not rewrite existing Git remotes. |
| [Zsh](home/dot_zshrc.tmpl) | Check both standard Homebrew prefixes when brew is absent from PATH. Preserve the default pager when bat is absent. | Check a fresh login on both architectures, including tmux, Starship and manual pages. |
| Checkout location | The manager, its UI, shortcut guide and reset-yabai bridges now use the source checkout. Existing environment overrides take precedence. | Launch shortcuts on a clean desktop. Other tools may still assume a particular layout. |
| [qutebrowser](modules/qutebrowser/README.md) | Removed the default cask and consumer capability. Diagnostics require the browser only with the module enabled. | Optional runtime validation requires the browser. Its config test renders with an explicit enable override. |

The dependency tool requires [Neovim’s lockfile](nvim/nvim-pack-lock.json).
Removed the upstream ignore rule after verifying that all 33 plugin revisions
match the saved dependency inventory. Home paths in snapshots now use `~/`.
Status resolves actual command paths on the current machine.

## Which code to keep or revisit

All 27 module directories are grouped below. The [defaults](home/.chezmoidata/10-modules.yaml) and local chezmoi data agree on the four disabled modules.

| Group | Modules | Recommendation |
| --- | --- | --- |
| Desktop | app-focus, appearance-pip, scratchpads, shortcut-guide, space-display, window-layout, notifications | Keep the current shortcut paths. Ghostty, skhd, yabai and borders were running. Test shared-display behavior separately. |
| Terminal | terminal-window-types, tmux-sessions, tmux-yazi | Preserve the session template and shortcuts. No default tmux socket was available for live verification. |
| Setup and recovery | dependencies, module-lifecycle, settings, system-uninstall | Keep validation, rollback and removal coverage during simplification. |
| [Upstream utilities](modules/utility-inventory.md) | gh-create-repo, kit-tts, macos-default-apps, todo, unescape-cli | Keep adapters thin. Review whether every external checkout must be fetched even when its command links are disabled. |
| Personal extras | agent-timer, markdown-clipboard | Keep separately selectable. Timer auto-start is already off. |
| Overlapping interfaces | dotfiles-manager, dotfiles-control-center | Both launchers exist here. Fn+Comma uses the manager to launch Codex. Compare settings, recovery and service operations before retiring either UI. |
| Disabled | hermes-agent, hyperspace, projects, qutebrowser | Representative targets render empty. Keep dormant modules out of the critical path. Check manual entry points and dependencies before deleting source. |

Five [agent experiment documents](docs/experiments/agentctl) moved outside the managed home tree. Existing copies in home directories were left alone. Retain the [Awrit migration](modules/terminal-window-types/install/remove-legacy-awrit-link.sh.tmpl) until old installations no longer need it. It checks the exact symlink target before unlinking.

## Verification boundary

The offline portability suite runs with `python3 tests/test_portability.py`.
A disposable copy built from Git-visible files rendered twice with zero changes
on the second pass. It used a new home and a nonstandard checkout directory.
Scripts and external downloads were excluded. A real clean Mac still needs
bootstrap, login, permissions, service recovery and multi-display checks.

The saved inventory lacks ten declarations, including Pandoc and several
module commands. Homebrew refused the yabai lookup because the tap was
untrusted, so the existing version snapshot was retained.

The public release check also found a [native contract test](modules/dotfiles-control-center/Tests/test_module.sh)
that forbids shell scripts. [CommandWorkflow](modules/dotfiles-control-center/Sources/ExtensionKit/CommandWorkflow.swift)
generates a Bash pipeline. Resolve that conflict before resuming native release work.
