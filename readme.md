# Devtools

My **personal** developer workbench, defined declaratively with [Nix](https://nixos.org/). One command takes a clean machine to a fully configured environment: system settings, applications, CLI tooling, shell, dotfiles, and an AI agent harness.

Everything is reproducible and version controlled. Configuration files are symlinked back into this repo, so editing a config here takes effect immediately without a rebuild.

## Supported Platforms

| Platform | Status |
| --- | --- |
| macOS on Apple Silicon (`aarch64-darwin`) | Supported |
| Windows on x86_64, in Git for Windows' bash | Supported |
| Linux on x86_64 (Ubuntu 24.04) | Supported |
| macOS on Intel | Not supported |
| WSL | Not supported as the shell environment (the Windows path is native, not WSL); WSL2 is installed only as Docker Desktop's backend |

## Install

```bash
git clone https://github.com/andrew-codes/devtools.git ~/developer/repos/devtools
cd ~/developer/repos/devtools
./setup.sh                      # the personal profile, the default
./setup.sh --profile work       # or the work profile; see Profiles below
```

`setup.sh` detects the OS and architecture and dispatches to the matching platform script: `setup/macOS.sh` on Apple Silicon, `setup/windows.sh` on Windows, `setup/linux.sh` on x86_64 Linux. On any other platform it prints what was detected and exits rather than attempting an install.

Pass `--profile personal` or `--profile work` to pick what the machine gets (see [Profiles](#profiles)). The choice is recorded, so later runs and `devtools-rebuild` need no flag.

On macOS and Linux nothing needs to be preinstalled beyond `git` and `curl`; the setup script bootstraps Nix itself. On Windows, run it from Git for Windows' bash -- you already have that, since it is what cloned this repo.

### macOS

The macOS script:

1. Installs [Determinate Nix](https://determinate.systems/) if `nix` is not already present.
2. Symlinks the repo to `~/.dotfiles`, which every config path resolves through.
3. Offers to rewrite the `user = "..."` line in `flake.nix` to match your macOS username, and sets its `uid = ...` line to this account's `id -u` (home-manager refuses to activate when they differ).
4. Trusts the Homebrew taps that already have something installed from them, so out-of-band installs survive later rebuilds. On a first-ever run there is no `brew` yet, so this is a no-op.
5. Acquires the Mac App Store apps listed in `mas-apps.nix` that the profile keeps, with `mas get`, then waits for each to land on disk.
6. Runs the first `darwin-rebuild switch` against the flake's `mac-<profile>` output.

Sign in to the Mac App Store before step 5; `mas` cannot authenticate on its own, and it prompts for an admin password when it has real work to do. App Store apps are acquired here, as the real user in the real login session, rather than through nix-darwin's `homebrew.masApps` -- that option runs outside the per-user launchd session `mas` needs, so it would fail on every rebuild. `homebrew.masApps` is deliberately left empty.

### Windows

Nix does not run natively on Windows, so `setup/windows.sh` carries by itself what nix-darwin and home-manager carry on macOS. It:

1. Ensures the latest Git for Windows, upgrading only when one is available.
2. Ensures native symlinks are allowed, enabling Developer Mode (one UAC prompt) if they are not. Every dotfile is a symlink into this repo, exactly as on macOS.
3. Symlinks the repo to `~/.dotfiles`.
4. Installs applications and CLI tools with `winget`.
5. Installs the two things winget cannot deliver -- the Hack Nerd Font and `kubeseal` (personal profile only) -- from their pinned upstream releases.
6. Installs Node via Volta and the global agent CLIs, then the Go CLIs and the no-mistakes release binary from the `andrew-codes` fork (see [no-mistakes](#no-mistakes-fork-release-binary); the work profile also gets firstmate from a fork, see [Fork tools](#fork-tools-work-profile)).
7. Links every dotfile, stubs `~/.env`, merges Claude Code's settings and MCP servers, installs the AXI session hooks, applies the Windows system defaults, and, on the personal profile, installs the Windows OpenSSH client if it is missing (git needs it to reach 1Password's agent) and wires up 1Password commit signing.

Expect UAC prompts during the winget step. Re-running is safe and is the supported way to apply later changes.

**[`setup/windows-parity.md`](setup/windows-parity.md) is the map**: every macOS package, config and system default, with what Windows does about it -- implemented, deliberately skipped with a reason, or deferred. Read it before adding anything to either platform.

Two consequences worth knowing up front: the shell is **bash**, not zsh, and WezTerm launches it by default; and the `twg` CLI is installed there from Atlassian's Windows binary via `install.ps1`.

### Linux

Linux takes the macOS route where it can: Determinate Nix, then the same `home.nix` applied by standalone home-manager (`homeConfigurations.linux-<profile>` in `flake.nix`, with its own `nixos-26.05` nixpkgs). `setup/linux.sh` does the rest, and is idempotent:

1. Installs Determinate Nix if `nix` is not already present.
2. Symlinks the repo to `~/.dotfiles`.
3. Installs, from apt (needs sudo, passwordless or from a terminal): Google Chrome (which `chrome-devtools-axi` drives), Docker Engine, and zsh. Each from the vendor's own signed repository or package, not Nix.
4. Applies the profile with home-manager. The login user and home directory are the machine's own, passed to the flake as `DEVTOOLS_USER` and `DEVTOOLS_HOME`; nothing about `andrew` is baked in.
5. Installs the herdr release binary (not in nixpkgs), pinned and checksummed, Claude Code with Anthropic's native installer (which then updates itself), and, on the personal profile, the Codex CLI with OpenAI's standalone installer.
6. Makes zsh the login shell.
7. Prints what is left for you: the empty secrets in `~/.env`, `twg login`, and `~/.gitconfig.local`.
8. Checks that the tools it installs are on PATH, and exits 1 if one is missing.

Run it as the login user, never as root. The machine is assumed to be a VM reached over SSH, so there is no 1Password desktop app: `SSH_AUTH_SOCK` is left alone so the agent your SSH client forwards keeps working, and commits sign through that agent with `ssh-keygen -Y sign`. Put the *public* half of the signing key in `~/.gitconfig.local`.

**[`setup/windows-parity.md`](setup/windows-parity.md) has the Linux section**: every macOS entry with what Linux does about it, and the decisions behind it. The Linux path was run twice, end to end, in an `ubuntu:24.04` amd64 container; it has not been run on a real VM, and the file's last section lists what that leaves to check.

### Applying Changes Later

After the first install, rebuild from anywhere with:

```bash
devtools-rebuild    # symlinked onto PATH on every platform
```

On macOS that runs `rebuild.sh` (`darwin-rebuild switch`); on Windows and Linux it re-runs `setup/windows.sh` or `setup/linux.sh`, which are idempotent. All read the machine's recorded profile; `devtools-rebuild --profile work` switches it.

### Profiles

Not every machine gets the same tools: a work machine may not be allowed 1Password, for one. A **profile** is a shared base plus a small overlay that removes things from it and, for `work`, takes firstmate from a fork.

| Profile | What it is |
| --- | --- |
| `personal` | Everything in this repo except backroom, which only `work` installs (macOS). The default whenever nothing selects a profile, so existing machines behave as before. |
| `work` | The base without 1Password and its CLI, gitops, telepresence, CodeQL, Dynamic Wallpaper Library, fluxcd, kubeseal, cloudflared and the `k8s` command, and with firstmate taken from the `andrew-codes` fork (see [Fork tools](#fork-tools-work-profile)). |

The overlay lives in `profiles.nix` (and is repeated by hand in `setup/windows.sh`, since Nix cannot run there). The `work` profile also drops everything that existed only to serve 1Password: the `SSH_AUTH_SOCK` override, the `~/.1password/agent.sock` link, the `~/.config/1Password/ssh/agent.toml` link, the `op-ssh-sign` signer and `core.sshCommand` pin in the OS-specific git config, the 1Password `IdentityAgent` in the OS-specific ssh config, and on Windows the OpenSSH client step and 1Password signing step.

Commit signing stays on for both: `commit.gpgsign` and `gpg.format = ssh` are in the shared `home/.gitconfig`. The `work` profile sets no signer program and no key; the key comes only from `~/.gitconfig.local`, which `home/.gitconfig` includes unconditionally and which is never tracked. Add yours there after setup (the same reminder printed for `personal`).

**Choosing a profile.** `setup.sh`, `setup/macOS.sh`, `setup/windows.sh`, `setup/linux.sh` and `rebuild.sh` all accept `--profile personal|work` and reject anything else. The choice is written to `~/.config/devtools/profile` (outside the repo, one word) and read back when no flag is given; with neither, it is `personal`. On macOS `rebuild.sh` builds the flake output for that profile -- `mac-personal` or `mac-work`; plain `mac` is kept and is the personal one.

On Apple silicon, `personal` also installs Rosetta 2 (a `postActivation` step in `configuration.nix`, skipped when already present and never fatal), because the CodeQL CLI's build tracer is an x86_64 binary. `work` has no CodeQL and so no Rosetta.

A profile only controls what gets installed and configured. Switching a machine from `personal` to `work` does not uninstall anything that is already there (Homebrew cleanup stays `none`), and a `gpg.ssh.program` that `personal` wrote into `~/.gitconfig.local` on Windows needs removing by hand (setup warns).

#### no-mistakes (fork release binary)

Every profile, on both platforms, installs the no-mistakes release binary from `github.com/andrew-codes/no-mistakes` (GitHub releases), never from upstream `kunchenguid/no-mistakes`. The version is pinned: `noMistakesVersion` in `home.nix` and `NO_MISTAKES_VERSION` in `setup/windows.sh` (bump both). `setup/no-mistakes.sh`, one bash script shared by both platforms, downloads `no-mistakes-v<version>-<os>-<arch>.tar.gz` (`.zip` on Windows), checks it against the release's `checksums.txt`, and replaces `~/go/bin/no-mistakes` (`no-mistakes.exe` on Windows) in one rename. A binary that already reports the pinned version is left alone. On macOS it runs as the `installNoMistakes` step of home-manager's activation; on Windows from Step 7 of `setup/windows.sh`.

The fork's macOS binaries are ad-hoc signed (arm64) or unsigned (amd64). `curl` sets no quarantine flag, so Gatekeeper never sees the download; the script still clears the flag, and re-signs an arm64 binary ad hoc if `codesign --verify` fails. A running daemon keeps its old binary until `no-mistakes daemon restart`; on Windows a running daemon locks the `.exe`, so the script warns (run `no-mistakes daemon stop` and re-run).

#### Fork tools (work profile)

`personal` installs no copy of firstmate; `home/bin/firstmate` only expects a checkout at `~/developer/firstmate`. `work` instead tracks the `main` branch of the fork, unpinned:

| Tool | Fork | Where it lives |
| --- | --- | --- |
| firstmate | `github.com/andrew-codes/firstmate` | cloned to `~/developer/firstmate` |

It is `setup/fork-tools.sh`, one bash script shared by both platforms. On macOS it runs as the `installForkTools` step of home-manager's activation (`home.nix`, work profile only), so `devtools-rebuild` runs it and nothing happens during Nix evaluation, which stays pure. On Windows it runs from Step 7 of `setup/windows.sh`. The clone goes over HTTPS (the repository is public, so there is no credential), never with a token.

Every run fast-forwards the clone to the fork's `main`. It never commits, resets, checks out, cleans or forces anything. A checkout is **left exactly as it is, with a warning, while the rest of setup carries on**, when it is not a git checkout of its own, has an `origin` other than the fork, has uncommitted changes (including untracked files), is mid merge or rebase, is not on `main`, or has local commits or has diverged from the fork's `main`. Fix the checkout and re-run.

### Required Manual Steps

Two files hold values that are specific to a single machine or are secret, so they are never tracked in this public repo.

| File | Purpose |
| --- | --- |
| `~/.env` | Secrets. Auto-created with every required key stubbed empty. The shell warns on every startup until each has a value. On the personal profile that includes `OP_SERVICE_ACCOUNT_TOKEN` (the agents vault's 1Password service account token); set it in `~/.env` and every shell, including `cc`, inherits it. |
| `~/.gitconfig.local` | This machine's git SSH signing key and author email (`git config --file ~/.gitconfig.local user.email you@example.com`); the tracked config sets neither. Setup prints a reminder if either is missing. On the personal profile on Windows it also holds the resolved 1Password signer path. |
| `~/.config/devtools/profile` | The machine's profile, `personal` or `work`. Written by `--profile`; see [Profiles](#profiles). |
| `~/.ssh/config.local` | Optional. Personal SSH hosts, included from the tracked `~/.ssh/config`. |

> **Note:** Homebrew uses `onActivation.cleanup = "none"`, so packages installed outside this repo are left alone on rebuild. Existing files at a managed path must be moved aside before the first activation; home-manager will not clobber them. `setup/windows.sh` moves them aside itself, to `<name>.bak`.

---

## What You Get

### Shell

- **zsh on macOS** with autosuggestions (`Ctrl-F` to accept) and syntax highlighting; **bash on Windows** (`home/.bashrc`), where Up/Down search history in place of autosuggestions and there is no syntax highlighting.
- A [starship](https://starship.rs/) prompt on both, showing directory, git branch/status, and command duration. Its config is a tracked `home/.config/starship.toml` shared by both platforms.
- **Secret loading.** `~/.env` is sourced and exported at startup so child processes (agents, MCP servers) inherit it.
- **Completions.** Tab-completion for the custom commands below. They are bash `complete -F` scripts, loaded natively by bash and through `bashcompinit` by zsh.
- Aliases: `..`, `add`, `m`, `cc`, `co`.

### Custom Commands

Scripts in `home/bin/` are symlinked individually into `~/.local/bin`. They are bash, so they run on both platforms.

| Group | Commands |
| --- | --- |
| Agents | `firstmate` (launch pi inside the firstmate repo) |
| Git | `gco` `db` `fa` `glg` `gnxt` `gwta` `lb` `nb` `pmb` `pull` `push` `rba` `rbc` `rbi` `rbs` `rh` `rs` `sb` `st` `stash` |
| Docker | `denv` `dka` |
| Projects | `oproj` `projs` (open and list repos under `$REPO_HOME`) |
| Kubernetes | `k8s` (kubectl against home-ops: `k8s <anything>` runs `kubectl <anything>` with the kubeconfig `op://home-ops/k8s/config` from 1Password; `personal` only) |
| Ports | `aup` (show what is listening on a port) `kaup` (kill it) |

### CLI Toolchain

Installed from nixpkgs on macOS: `ripgrep`, `fd`, `eza`, `fzf`, `jq`, `yq`, `lazygit`, `neovim`, `uv`, `shfmt`, `bash`, `python3`, `dotnet-sdk_8`, `powershell`, `gh`, `kubectl`, `kubeseal`, `fluxcd`, `cloudflared`, `terraform`, `ansible`, `volta`. The Hack Nerd Font comes from the `font-hack-nerd-font` Homebrew cask. The work profile drops `kubeseal`, `fluxcd` and `cloudflared`.

The same set comes from `winget` on Windows, except `ansible` (no Windows control node), `bash` (the Unix shell is Git Bash), `kubeseal` and the Hack Nerd Font (no winget package -- taken from their pinned upstream releases). `setup/windows-parity.md` lists every id.

Node.js is managed by [Volta](https://volta.sh/), which pins each global CLI to the Node version it was installed with, so changing your default Node version never breaks an installed tool.

### Applications

Installed via Homebrew and the Mac App Store on macOS, via `winget` on Windows:

| App | Purpose | Windows |
| --- | --- | --- |
| [WezTerm](https://wezterm.org/) | Terminal emulator | Yes, defaulting to bash |
| [1Password](https://1password.com/) + CLI | Passwords, SSH agent, commit signing | Yes. Personal profile only |
| [Docker Desktop](https://www.docker.com/products/docker-desktop/) | Containers | Yes |
| [Lens](https://k8slens.dev/) | Kubernetes IDE | Yes |
| [Zed](https://zed.dev/) | Editor, `core.editor` for git | Yes |
| [Claude Code](https://www.anthropic.com/claude-code) | Anthropic coding agent | Yes |
| [Logi Options+](https://www.logitech.com/software/logi-options-plus.html) | Logitech device configuration | Yes |
| [Raycast](https://raycast.com/) | Launcher (replaces Spotlight on macOS) | Yes, from the Microsoft Store (`9PFXXSHC64H3`, via winget's `msstore` source) |
| [Dia](https://www.diabrowser.com/) | Browser. Always the latest | Yes, its own installer (no winget package) |
| [Google Chrome](https://www.google.com/chrome/) | Browser `chrome-devtools-axi` drives for screenshots and UI checks | Yes (`Google.Chrome`) |
| [tmux](https://github.com/tmux/tmux) | Terminal multiplexer | No -- WezTerm's own panes |
| [herdr](https://herdr.dev/) | Agent session multiplexer | Not yet; Windows is an upstream beta |
| [gitops](https://github.com/weaveworks/weave-gitops) / [telepresence](https://www.telepresence.io/) | Kubernetes workflow CLIs. Personal profile only | No |
| Dynamic Wallpaper Library | Wallpapers (Mac App Store). Personal profile only | No -- macOS only |

Every one of these decisions, with its reason, is in [`setup/windows-parity.md`](setup/windows-parity.md).

### AI Agent Harness

The environment is built around [pi](https://pi.dev/) as the primary agent harness.

**Agent CLIs** (installed globally, `--ignore-scripts` for supply-chain safety):

- `pi` - the coding agent itself
- [AXI](https://axi.md/) tools, token-efficient CLIs designed for agent use: `gh-axi`, `chrome-devtools-axi`, `quota-axi`, `npm-axi`, `lavish-axi` (HTML artifacts as a review surface), `tasks-axi` (task and backlog manager)
- [`no-mistakes`](https://github.com/andrew-codes/no-mistakes) - AI-gated push pipeline (review, test, lint before code lands)
- [`treehouse`](https://github.com/kunchenguid/treehouse) - pooled, reusable git worktrees

**pi extensions**, declared in `home/.pi/agent/settings.json` and installed by pi itself:

| Extension | Capability |
| --- | --- |
| `pi-mcp-adapter` | MCP servers behind a single token-efficient proxy tool |
| `pi-subagents` | Autonomous sub-agents in isolated sessions |
| `pi-subdir-context` | Auto-loads `AGENTS.md` / `CLAUDE.md` walking up the tree |
| `pi-yaml-hooks` | YAML-defined lifecycle hooks |
| `codex-fast-mode`, `openai-server-compaction` | Model and context tuning |

**pi extensions written here**, symlinked into `~/.pi/agent/extensions/` where pi auto-discovers them:

| Extension | Capability |
| --- | --- |
| `terminal-status-title.js` | Live session name and agent status in the terminal title |
| `axi-ambient-context.js` | Appends `lavish-axi` and `tasks-axi` ambient context to pi's system prompt |

**Session hooks** (`home/.pi/agent/hook/hooks.yaml`) run on every new pi session: warm up the AXI CLIs, and run `no-mistakes init` when inside a git repo so each repo is gated automatically without manual per-repo setup.

**AXI ambient context.** `lavish-axi` and `tasks-axi` can put their current state -- live Lavish review sessions, the task backlog -- in front of the agent from the first turn, instead of costing a tool call to discover. Each ships a `setup hooks` command that wires this into Claude Code, Codex, OpenCode and GitHub Copilot CLI; activation runs both on every rebuild, which is a no-op once installed and repairs the hook path after a reinstall moves the binaries. Neither supports pi, so `home/.pi/agent/extensions/axi-ambient-context.js` does the same job there through pi's `before_agent_start` event.

Because those commands write into `~/.claude/settings.json`, that one file is applied by merge during activation rather than symlinked out of the repo like the rest -- otherwise every hook install rewrote the tracked file with a machine-specific path. Editing `home/.config/.claude/settings.json` therefore needs a rebuild to take effect.

**MCP servers** (`home/.config/mcp/mcp.json`): Context7 for library documentation. Secrets are referenced as `${VAR}` and resolved from the environment at connection time, never stored in the file.

**Atlassian tooling.** Jira and Confluence are reached through the [`twg` CLI](https://developer.atlassian.com/cloud/twg-cli/), not an MCP server, and `home/AGENTS.md` instructs every agent to use the `twg-axi` wrapper -- a drop-in CLI that mirrors `twg`'s command surface exactly but returns TOON instead of JSON -- and never the Rovo MCP. A CLI keeps the tool definitions out of the model's context until they are actually needed, and one authenticated binary serves every harness. `twg` is pinned to an exact version in `home.nix` and installed during activation as `twg-axi`'s dependency; run `twg login` once by hand afterwards, since its OAuth flow is interactive and cannot run inside a rebuild.

On Windows, `setup/windows.sh` installs the same pinned `twg` version with Atlassian's `install.ps1`, which verifies the Windows binary against the published checksums, and installs `twg-axi` alongside it. Run `twg login` once by hand there too. If `twg` is missing, the rule in `home/AGENTS.md` still applies: agents say so and stop rather than falling back to an MCP.

**Shared agent context.** A single `home/AGENTS.md` is symlinked to both `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`, so every harness follows the same instructions. Hand-written agent skills live in `skills/` and subagents in `subagents/`, tool-neutral and outside `home/`. Each skill is symlinked individually into the directories pi, Claude Code and Codex read, which stay real directories so third-party skills installed there never reach this repo. A subagent source holds only what every tool shares (`name`, `description`, the prompt); the model, the tool list and the sandbox differ per tool, so they sit in `subagents/layers/<tool>.yaml` (one block per agent, read with `yq`) and `setup/subagents.sh` generates each tool's file from the two. The `create-subagent` skill walks through adding one and writes both parts. Those are pinned in `third-party-skills.txt` and installed by `setup/third-party-skills.sh` on every rebuild; the `twg-*` skills come from `twg skills install` at the pinned `twg` version. Only hand-written skills are versioned here. To add a third-party skill, use the `install-skill` skill, which asks firstmate to add its line to the manifest.

### Git and SSH

Git config is layered so shared settings stay tracked while machine-specific and OS-specific values do not:

```text
~/.gitconfig              this machine's own file, untracked
  -> ~/.gitconfig.shared      tracked, shared settings (home/.gitconfig)
       -> ~/.gitconfig.os         1Password signing paths (empty for the work profile)
       -> ~/.gitconfig.local      machine-specific signing key and user.email, untracked
```

`~/.gitconfig` is never part of this repo, on any platform. `git config --global` and `gh auth login` write to it, and what they write holds paths that only work on that machine. Setup only makes sure that it includes `~/.gitconfig.shared` (`setup/gitconfig.sh`) and leaves everything else in it alone. A value below the include wins over the shared one.

Put a setting for one machine in `~/.gitconfig.local`, and one for an operating system in that system's `home/.gitconfig.<os>` file. `home/.gitconfig` holds the shared defaults, never a path of one machine.

`~/.gitconfig.os` points at `home/.gitconfig.macos`, `home/.gitconfig.windows` or `home/.gitconfig.linux` depending on the platform, or at the empty `home/.gitconfig.work` on the work profile (on macOS and Windows; Linux has no 1Password desktop app under either profile, so it always takes its own file). SSH follows the same pattern: a tracked `~/.ssh/config` includes an untracked `~/.ssh/config.local` for personal hosts and `~/.ssh/config-os` (`config-macos`, `config-windows`, `config-linux` or the empty `config-work`). Both Includes sit above every `Host` block, so they apply to every host. ssh keeps the first value it reads, so `config.local` wins over `config-os`, and both win over the tracked hosts.

On the personal profile 1Password acts as the SSH agent and signs commits, with the offered key declared in `home/.config/1Password/ssh/agent.toml`. On macOS git reaches it through the `SSH_AUTH_SOCK` socket, `~/.1password/agent.sock`, which devtools links to 1Password's real socket under `~/Library/Group Containers` (the link dangles while 1Password is not running); on Windows it listens on the OpenSSH agent named pipe, which only the native `ssh.exe` can speak, so `.gitconfig.windows` sets `core.sshCommand` to it by absolute path. The work profile has none of this and signs with the key named in `~/.gitconfig.local`.

### System Defaults

**macOS:** dark mode, fast key repeat, auto-hiding dock and menu bar, all file extensions visible, Finder in list view, no desktop icons, tap-to-click disabled, and Spotlight indexing turned off since Raycast replaces it.

**Windows:** dark mode, fast key repeat, all file extensions visible, no desktop icons, tap-to-click disabled. Taskbar auto-hide, Explorer's default view and Windows Search are deliberately left alone -- `setup/windows-parity.md` says why for each.

### Edit-in-Place Configs

These are symlinked out of the repo on both platforms, so edits apply immediately with no rebuild: WezTerm, Neovim, starship, herdr, bash (`.bashrc`), pi (settings, models, theme, extensions, hooks), and the global gitignore.

Claude Code's `settings.json` is the exception: the AXI `setup hooks` commands write into it, and their writes follow symlinks, so it is merged in during activation and needs a rebuild instead.

Windows needs native symlinks for any of this, which is why `setup/windows.sh` turns on Developer Mode before it links anything.

---

## Repo Layout

```text
flake.nix              Inputs (nixpkgs, nixpkgs-linux, nix-darwin, home-manager, nix-homebrew), the mac-personal / mac-work hosts ("mac" = personal) and the linux-personal / linux-work home configurations
profiles.nix           The per-profile overlay: what the work profile removes from the base
configuration.nix      System level: macOS defaults, Homebrew formulae and casks
home.nix               User level: packages, zsh, dotfile symlinks, activation scripts
mas-apps.nix           Mac App Store apps, applied by setup/macOS.sh (not by nix-darwin)
setup.sh               Detects OS/arch, dispatches to the matching setup/ script
setup/profile.sh       Resolves, validates and records the machine's profile
setup/subagents.sh     Every harness's subagent files, generated from subagents/ and its per-tool layers
setup/third-party-skills.sh  Installs third-party-skills.txt at its pinned refs
setup/no-mistakes.sh   The no-mistakes release binary from the andrew-codes fork, every profile
setup/fork-tools.sh    The work profile's firstmate, cloned and kept current from the fork
setup/macOS.sh         First-time bootstrap for macOS on Apple Silicon
setup/windows.sh       Setup and rebuild for Windows; stands in for nix-darwin and home-manager
setup/linux.sh         Setup and rebuild for Ubuntu on x86_64: Nix, apt tools, home-manager, herdr, login shell
setup/windows-parity.md  Every macOS entry mapped to its Windows and Linux decision
rebuild.sh             Apply changes on macOS (also on PATH as devtools-rebuild)
home/                  Every tracked dotfile, symlinked into place
  bin/                 Custom commands -> ~/.local/bin
  bin-completion/      Their bash completions
  .bashrc              The Windows shell, peer of programs.zsh in home.nix
  .pi/agent/           pi harness config
  .config/mcp/         MCP server definitions
```

Outside `home/`, because they are linked entry by entry rather than mirrored into `~`:

```
skills/                Hand-written agent skills, one directory each
subagents/             Tool-neutral subagents, one markdown file each
  layers/              Per-tool model, tool list and sandbox: claude, pi, codex
third-party-skills.txt Third-party skills: `<owner/repo> <git ref> <skill>`
```

## Customizing

Anything that changes what is installed or configured needs a decision on every platform, and a row for each in `setup/windows-parity.md`.

| To add | Edit |
| --- | --- |
| A CLI from nixpkgs | `home.packages` in `home.nix`, and `WINGET_PACKAGES` in `setup/windows.sh` |
| Something one profile should not get | `remove` in `profiles.nix`, and `WORK_OMIT_WINGET_PACKAGES` or the `WITH_*` flags in `setup/windows.sh` |
| A tool the work profile takes from a fork | `setup/fork-tools.sh` (shared by both platforms), plus `forkTools` in `profiles.nix` and `WITH_FORK_TOOLS` in `setup/windows.sh` |
| A GUI app or Homebrew formula | `homebrew.casks` / `brews` in `configuration.nix`, and `WINGET_PACKAGES` |
| A Mac App Store app | `mas-apps.nix`, then re-run `setup/macOS.sh` (not `homebrew.masApps`) |
| A global npm CLI | `globalNpmPackages` in `home.nix` and `GLOBAL_NPM_PACKAGES` in `setup/windows.sh` |
| A Go CLI | `goPackages` in `home.nix` and `GO_PACKAGES` in `setup/windows.sh` (pinned to a release tag) |
| A required secret | `secretEnvVars` in `home.nix` and `SECRET_ENV_VARS` in `setup/windows.sh`; it is stubbed into `~/.env` on the next rebuild, and the shells warn about it until it has a value |
| A custom command | Drop a bash executable in `home/bin/`; it is picked up automatically on both platforms |
| A pi extension | `packages` in `home/.pi/agent/settings.json` |
| An agent skill you wrote | Add `skills/<name>/SKILL.md`; rebuild links it for pi, Claude Code and Codex |
| A third-party agent skill | A line in `third-party-skills.txt` pinned to a commit SHA; never copy its files into `skills/` |
| A subagent | Ask for the `create-subagent` skill, or by hand: add `subagents/<name>.md` (`name`, `description`, prompt) and, per tool that needs one, its `<name>:` block with `model:` and `tools:` in `subagents/layers/<tool>.yaml`; `setup/subagents.sh` generates the Claude Code, pi and Codex files on every rebuild. `skip: true` in its block keeps it out of that tool |
| The prompt | `home/.config/starship.toml` (shared, edit-in-place) |
