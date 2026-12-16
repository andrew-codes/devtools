# Project notes for agents

Deliberate decisions in this repo - do NOT silently revert them:

- `homebrew.onActivation.cleanup = "none"` in `configuration.nix` is intentional. These machines carry Homebrew packages that are deliberately not managed here - notably non-development oriented apps, like `snagit` and `moonlight`. `uninstall` or `zap` would delete all of them on the next rebuild. This setting previously was `zap` to force declaring every package in Nix; that traded away too much for reproducibility we do not get anyway, since much of the machine predates this config. Declare new packages in `configuration.nix` regardless.
- Never commit `.no-mistakes/` validation evidence to this public repo. `.no-mistakes/` is gitignored; if a validation pipeline stages evidence into a branch, drop it before merging.
- Claude Code and pi share one harness configuration; there is no Claude-specific copy to edit. Hand-written skills live in `skills/` (linked one by one into `~/.agents/skills` and `~/.claude/skills`, which stay real directories) and tool-neutral subagents in `subagents/`, with per-tool model, tools and sandbox in `subagents/layers/` (each tool's file is generated into its real directory by `setup/subagents.sh`), third-party skills are pinned in `third-party-skills.txt`, session-start actions in `home/.pi/agent/hook/session-start.sh` (referenced by both `hooks.yaml` and `home/.config/.claude/settings.json`), and MCP servers in `home/.config/mcp/mcp.json` (synced into Claude's stateful `~/.claude.json` by `home.activation.syncClaudeMcp` in `home.nix`). Edit the shared source, not `~/.claude/*`.
- A path under `~` that a third-party installer writes to must not be an out-of-store symlink into this repo: those writes follow symlinks straight into the tracked, public checkout. `home.nix` handles the known cases differently on purpose - keep the directory real and link only our own entries into it (`~/.agents/skills` and the other skill and subagent directories), suppress the write (`--skip-skills` for the twg installer, which `twg skills install` replaces), merge instead of link (`syncClaudeMcp`, `syncClaudeSettings`), keep the file real and have it include our link (`ensureGitconfig`, Linux only; macOS and Windows still link `~/.gitconfig` itself), or accept the write because the target is unmanaged. Check which applies before adding a `home.file` entry or an installer call.

## Three platforms

macOS is Nix (`configuration.nix` + `home.nix`); Windows is `setup/windows.sh` alone, because Nix has no native Windows support. Windows means native Windows in Git for Windows' bash - not WSL - and the shell there is bash, not zsh. Linux (Ubuntu 24.04, x86_64) is the same `home.nix` through standalone home-manager (`homeConfigurations.linux-<profile>`) plus `setup/linux.sh`; `home.nix` branches per OS on `pkgs.stdenv`.

`setup/windows-parity.md` maps every macOS package, config and system default to its Windows and Linux decision. It is the contract, not a summary: anything added to any platform needs a row there. Some lists (npm globals, Go CLIs, secrets) are necessarily duplicated between `home.nix` and `setup/windows.sh` - bump both.

Scripts in `home/bin/` are bash so they run on every platform. Validate them with `shellcheck`, not `zsh -n`; only `rebuild.sh` is still zsh.

## Validating changes without mutating the machine

This repo configures a real machine and agent sessions usually run on that machine. `setup.sh`, `setup/macOS.sh`, `setup/windows.sh`, `setup/linux.sh`, `rebuild.sh`, `darwin-rebuild switch`, `brew`, `mas`, `winget`, `pi install`, and `npm install -g` all change live state, so none of them are validation steps. Use instead:

- `nix flake check` and `nix eval .#darwinConfigurations.mac.system.outPath` - evaluate the entire configuration without activating it.
- `nix flake check --all-systems --no-build` and `nix eval --raw .#homeConfigurations.linux-personal.activationPackage.drvPath` (and `linux-work`) - the same for Linux. Compare the three `darwinConfigurations.*.system.drvPath` before and after a change to prove macOS did not move.
- `shellcheck` for the bash scripts, including `setup/windows.sh`, `setup/linux.sh`, `home/.bashrc` and everything in `home/bin/`. `zsh -n` only for `rebuild.sh`; shellcheck rejects zsh outright (SC1071).

Sessions normally run on the macOS machine, so the Windows path cannot be executed at all from here: `shellcheck` and `bash -n` are the whole of what can be checked. The Linux path can be run in a throwaway `ubuntu:24.04` amd64 Docker container with a non-root user and passwordless sudo (Nix needs `--init none` and `filter-syscalls = false` there); that covers Nix, apt and the installers but not systemd, a TTY or a real login. Say plainly what stayed unverified rather than implying it was tested. Verify winget package ids against the `microsoft/winget-pkgs` manifests (`gh api repos/microsoft/winget-pkgs/contents/manifests/<first-letter>/<Publisher>/<Package>`) instead of trusting a remembered id.

This repo has no CI: there is no `.github/` directory, so pull requests legitimately report zero checks. Do not add a workflow to make a pipeline look green.

## Re-running the Windows parity sync

Run this after changing the macOS path, or on request. Read the files rather than trusting `setup/windows-parity.md`; the point is to catch drift.

1. List every macOS input: `configuration.nix` (brews, casks, `system.defaults`, activation scripts), `home.nix` (`home.packages`, `globalNpmPackages`, `goPackages`, `secretEnvVars`, `home.file`, `home.activation.*`), `mas-apps.nix`, `home/bin/`.
2. Diff each against `setup/windows.sh` (`WINGET_PACKAGES`, `GLOBAL_NPM_PACKAGES`, `GO_PACKAGES`, `SECRET_ENV_VARS`, Step 8 links). Package names and version ranges must match `home.nix` exactly.
3. Give every difference a row in `setup/windows-parity.md`: **Implemented**, **Skipped** (why it does not apply) or **Deferred** (what is in the way). If there is no Windows equivalent, say so; do not guess one.
4. Verify against the real source, never from memory: winget ids with `gh api repos/microsoft/winget-pkgs/contents/manifests/<first-letter>/<Publisher>/<Package>` and npm packages with `npm view <pkg> version os engines` plus a read of the README's platform claims. Do not use a variable named `path` in zsh; it is tied to `PATH`.
5. Run `bash -n` and `shellcheck` on `setup/windows.sh`. Nothing else on Windows can run from here, so the PR must list which steps went unexecuted.

## Maintaining this file

Keep this file for knowledge useful to almost every future agent session in this project.
Do not repeat what the codebase already shows; point to the authoritative file or command instead.
Prefer rewriting or pruning existing entries over appending new ones.
When updating this file, preserve this bar for all agents and keep entries concise.
