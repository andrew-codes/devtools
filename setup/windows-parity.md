# Parity inventory: Windows and Linux

Every piece of software and configuration the macOS path installs, mapped to
what the Windows path and the Linux path do about it. Nothing is left stated by
omission: each row is **Implemented**, **Skipped** (with the reason it does not
apply), or **Deferred** (applicable, but not done here, with what is in the way).

The macOS side is `setup/macOS.sh` + `configuration.nix` + `home.nix` +
`mas-apps.nix` + `home/`. The Windows side is `setup/windows.sh` alone: Nix has
no native Windows support, so one script carries what nix-darwin and
home-manager carry over there. The Linux side is the [Linux section](#linux) at
the end: the same `home.nix` through standalone home-manager, plus
`setup/linux.sh`. Everything above that section is about Windows, except the
Profiles table, which names both.

When you add something to the macOS path, add a row here for Windows **and** for
Linux.

## Profiles

A machine has a **profile**, `personal` or `work`. `personal` is everything
installed before profiles existed and is the default whenever nothing selects
one. `work` is the same base minus an overlay that removes, plus one difference
that swaps rather than removes: firstmate comes from the
`andrew-codes` fork (see the rows below). On macOS `work` also installs one
package that `personal` does not, `backroom` (see Applications). `profiles.nix` holds the overlay for macOS, and
`setup/windows.sh` repeats it by hand (`WORK_OMIT_WINGET_PACKAGES`,
`WITH_1PASSWORD`, `WITH_KUBESEAL`, `WITH_FORK_TOOLS`) because Nix cannot evaluate here. Change both
together. Linux evaluates `profiles.nix` itself, so it needs no copy.

The profile is recorded outside the repo in `~/.config/devtools/profile` by
`setup/profile.sh`, which `setup.sh`, `setup/macOS.sh`, `setup/windows.sh` and
`rebuild.sh` all call. `--profile personal|work` writes the record; otherwise it
is read; otherwise `personal`. Any other value is rejected.

| macOS (`work` removes) | Windows (`work` removes) | Decision |
| --- | --- | --- |
| casks `1password`, `1password-cli` | `AgileBits.1Password`, `AgileBits.1Password.CLI` | **Implemented.** Both are filtered out of `WINGET_PACKAGES` for `work`. |
| cask `claude` (Claude Desktop) | `Anthropic.Claude` | **Implemented.** `personal` only; filtered out of `WINGET_PACKAGES` for `work`. Id verified against `microsoft/winget-pkgs` (`Anthropic.Claude`, "Your AI partner on desktop"). |
| cask `codex` (Codex CLI, OpenAI's `codex` command) | `OpenAI.Codex` | **Implemented.** `personal` only; filtered out of `WINGET_PACKAGES` for `work` (`WORK_OMIT_WINGET_PACKAGES`). Id verified against `microsoft/winget-pkgs` (`OpenAI.Codex`, PackageName "Codex CLI", published by OpenAI's release workflow). The macOS cask is homebrew-cask's `codex`, which installs the official release binary. Neither route self-updates; both update through the normal flow (`brew upgrade` on rebuild, `winget upgrade` on re-run). Windows path not executed by the author. |
| cask `chatgpt` (ChatGPT app, which carries Codex desktop) | - | **Deferred** on Windows, `personal` only on macOS. `OpenAI.Codex` on winget is the Codex CLI, and `OpenAI.ChatGPT` exists in winget-pkgs but has not been checked to include Codex desktop. Replaces Homebrew's deprecated `codex-app` cask. |
| cask `codeql` (CodeQL CLI) | - | **Deferred.** `personal` only on macOS. No winget package exists (checked `microsoft/winget-pkgs`; nixpkgs' `codeql` is Linux-only too). The only Windows source is the ~420 MB `codeql-win64.zip` from `github/codeql-cli-binaries`, a bundle with its own directory tree that needs unpacking and a PATH entry, which is more than the single-binary fallbacks this script carries (`kubeseal`). |
| `postActivation` installs Rosetta 2 (`softwareupdate --install-rosetta`) on Apple silicon, `personal` only | - | **Skipped.** Rosetta is macOS only. It exists for the CodeQL CLI's x86_64 build tracer; the Windows CodeQL bundle is native (and deferred above). Gated by `rosetta` in `profiles.nix`, which `work` sets to `false`. |
| brews `weaveworks/tap/gitops`, `datawire/blackbird/telepresence` | - | **Skipped** on Windows: neither is installed there under any profile (see Applications). |
| Mac App Store `Dynamic Wallpaper Library` (`mas-apps.nix`) | - | **Skipped** on Windows: no Mac App Store. `setup/macOS.sh` skips it for `work` through `profiles.masAppLines`. |
| `home.packages` `fluxcd` | `FluxCD.Flux` | **Implemented.** Filtered out of `WINGET_PACKAGES` for `work`. |
| `home.packages` `cloudflared` | `Cloudflare.cloudflared` | **Implemented.** Filtered out of `WINGET_PACKAGES` for `work`. |
| `home.packages` `kubeseal` | the pinned `kubeseal` release download (step 5) | **Implemented.** Not downloaded for `work`. |
| `home/bin/k8s` (kubectl with the home-ops kubeconfig from 1Password), `personal` only | linked with the other `home/bin` scripts, except under `work` | **Implemented.** Same bash script, needs `op` (1Password CLI) and `kubectl`, both installed for `personal`. The `profiles.nix` `remove.bin` list is mirrored by a `work` guard in the link loop. No shell completion: the repo wires up none for `kubectl`. |
| oh-my-zsh `fluxcd` plugin | - | **Skipped** on Windows: it is a zsh plugin (see Shell). On macOS it is dropped for `work`, since it wraps a CLI `work` does not get. |
| `home.sessionVariables.SSH_AUTH_SOCK` -> 1Password socket | - | **Skipped** on Windows under every profile (see Shell). On macOS it is `personal` only. |
| `~/.1password/agent.sock` link -> 1Password's macOS agent socket | - | **Skipped.** macOS `personal` only; Windows serves a named pipe, so there is no socket file to link. |
| `~/.config/1Password/ssh/agent.toml` link | same link | **Implemented.** `personal` only on both platforms. |
| `home.activation.installNoMistakes` (`noMistakesVersion`): `setup/no-mistakes.sh` installs the `andrew-codes/no-mistakes` release binary into `~/go/bin` | `setup/windows.sh` step 7 runs the same `setup/no-mistakes.sh` with `NO_MISTAKES_VERSION` (bump both) | **Implemented**, all profiles. One bash script shared by both platforms: downloads `no-mistakes-v<version>-<os>-<arch>.tar.gz` (`.zip` on Windows, extracted with PowerShell's `Expand-Archive` because Git for Windows has no `unzip`), verifies it against the release's `checksums.txt`, replaces the binary in one rename. Replaces both the old pinned upstream `go install` and the old fork source build; nothing installs `kunchenguid/no-mistakes` any more. On macOS the fork's arm64 binary is ad-hoc signed and its amd64 one unsigned; `curl` sets no quarantine flag and the script re-signs ad hoc if `codesign --verify` fails. A running daemon locks `no-mistakes.exe` on Windows (the script warns; run `no-mistakes daemon stop` and re-run). Windows path not executed by the author. |
| `home.activation.installForkTools` (`work` only): `setup/fork-tools.sh` clones `andrew-codes/firstmate` (`main`) and fast-forwards it | `setup/windows.sh` step 7 runs the same `setup/fork-tools.sh`, `WITH_FORK_TOOLS=1` for `work` | **Implemented.** One bash script shared by both platforms, so the guards and the update logic cannot drift. macOS runs it in home-manager activation (no network at evaluation, and the `personal` evaluation has no such step); Windows runs it in step 7. Clone: `~/developer/firstmate`, over HTTPS. Updates are `git fetch` plus `git merge --ff-only` only, and a checkout with uncommitted changes, on another branch, diverged or ahead, mid merge/rebase, or whose `origin` is not the fork is left untouched with a warning while setup continues. Not executed on Windows by the author. |
| `~/developer/firstmate` (assumed by `home/bin/firstmate`, installed by nothing) | same | **Implemented for `work`** by the row above. **Unchanged for `personal`**: devtools still installs nothing there on either platform. |
| `~/.gitconfig.os` -> `.gitconfig.macos` / `.gitconfig.windows` (op-ssh-sign, `core.sshCommand`) | same | **Implemented.** `work` links the empty `home/.gitconfig.work` instead, so no signer program and no ssh pin is set. On Windows the link is replaced, so one left by an earlier `personal` run stops pointing at 1Password. |
| `~/.ssh/config-os` -> `.ssh/config-macos` / `.ssh/config-windows` (1Password `IdentityAgent`) | same | **Implemented.** `work` links the empty `home/.ssh/config-work`. |
| - | step 13, Windows OpenSSH client | **Implemented.** `personal` only: it exists solely so `core.sshCommand` can reach 1Password's named-pipe agent. `work` has no such pin and git uses its bundled ssh. |
| - | step 14, 1Password commit signing (`gpg.ssh.program` in `~/.gitconfig.local`) | **Implemented.** `personal` only. `work` sets no signer; if a machine switched profiles and still carries 1Password's signer in `~/.gitconfig.local`, step 14 warns rather than editing that untracked file. |

Commit signing stays on for both profiles: `commit.gpgsign = true` and
`gpg.format = ssh` are in the shared `home/.gitconfig`, and `work` sets neither a
signing program nor a key. The key always comes from the untracked
`~/.gitconfig.local`, which `home/.gitconfig` includes unconditionally, so the
missing-key reminder (`configuration.nix` on macOS, step 14 on Windows) applies
to both profiles unchanged.

Not changed by a profile: what is already installed on a machine. Homebrew
cleanup stays `none` and nothing here uninstalls, so moving a machine from
`personal` to `work` stops managing the removed items; it does not remove them.

## Target

Native Windows on x86_64 with **Git for Windows' bash** as the shell -- not
WSL. That is what HO-243 asks for ("bash should be the default shell for
wezterm", and the repo is cloned with Git for Windows before setup runs).

`home/.gitconfig.windows` and `home/.ssh/config-windows` predate this work and
were written for WSL. They keep their names and their place in the existing
`home/.gitconfig` -> `~/.gitconfig.os` include scheme; only their contents moved
to native Windows.

WSL2 is installed (with no distribution) for one reason: it is Docker
Desktop's backend, and without it Docker Desktop shows a "WSL not installed"
dialog on first launch. Step 4 installs it after the winget packages and asks
for a reboot. The shell and dev environment stay native; nothing runs inside a
WSL distribution, and the script never starts Docker Desktop.

## Platform machinery

| macOS | Windows | Decision |
| --- | --- | --- |
| Determinate Nix (`setup/macOS.sh` step 1) | - | **Skipped.** Nix has no native Windows support; it runs only under WSL, which is not this target. |
| nix-darwin (`configuration.nix`) | `setup/windows.sh` steps 4 and 12 | **Implemented** directly: winget for packages, `reg.exe` for system defaults. |
| home-manager (`home.nix`) | `setup/windows.sh` steps 6-11 | **Implemented** directly: symlinks, activation-equivalent steps, secrets file. |
| `flake.nix` / `flake.lock` pinning | pinned version constants in `setup/windows.sh` | **Implemented**, weaker. winget resolves "latest" per package; only the two non-winget downloads are version-pinned. |
| `~/.dotfiles` symlink | same | **Implemented** (step 3). |
| `rebuild.sh` -> `devtools-rebuild` | `setup/windows.sh` -> `devtools-rebuild` | **Implemented.** Re-running the setup script *is* the rebuild; it is idempotent by design. Both take `--profile personal\|work` and otherwise read the recorded profile (see Profiles). |
| `setup.sh` dispatch | same | **Implemented.** `./setup.sh` detects `msys`/`cygwin` and execs `setup/windows.sh`; `--profile` is passed through. |
| `setup/profile.sh` (profile flag, record and validation) | same script | **Implemented.** One bash script, shared by both platforms. |
| `flake.nix` `mac-<profile>` outputs (`mac` stays personal) | - | **Skipped.** Nix-only; `setup/windows.sh` filters its lists directly. |
| Mac App Store apps (`mas-apps.nix`, `mas`) | - | **Skipped.** No Mac App Store on Windows. The one entry (Dynamic Wallpaper Library) is a wallpaper app, not dev tooling. |
| Homebrew + `nix-homebrew` | winget | **Implemented.** winget is the default; the two exceptions below say why. |
| `home.activation.buildDiaSkills` (flattens `write-blog-post` into `~/.config/dia/skills`) | - | **Deferred.** Dia is installed on Windows now (see the `thebrowsercompany-dia` row), but where its Windows build reads skills from is unverified, so no file is generated. |
| `preActivation` swap of the `claude-code` cask for `claude-code@latest` | - | **Skipped.** Homebrew-only; winget has a single `Anthropic.ClaudeCode` package, so there is no second channel to conflict with. |
| - (macOS ships `ssh`) | Windows OpenSSH Client capability | **Implemented** (step 13), `personal` profile only. `.gitconfig.windows` pins `core.sshCommand` to the literal `C:/Windows/System32/OpenSSH/ssh.exe` (git config takes no environment expansion) because only the native client reaches 1Password's named-pipe agent, and that client is an optional feature. The step installs it with `Add-WindowsCapability` (the inbox feature, not the winget package, which lands elsewhere) and warns if it still is not there. |

## Applications (`configuration.nix` casks and brews)

| macOS | Windows | Decision |
| --- | --- | --- |
| `wezterm` | `wez.wezterm` | **Implemented.** Defaults to Git Bash on Windows - see "Shell" below. |
| `1password` | `AgileBits.1Password` | **Implemented.** `personal` only. |
| `1password-cli` | `AgileBits.1Password.CLI` | **Implemented.** `personal` only. |
| `docker-desktop` | `Docker.DockerDesktop` | **Implemented.** Step 4 also installs WSL2 with no distribution (Docker's backend only) and warns that a reboot is needed. |
| `lens` | `Mirantis.Lens` | **Implemented.** |
| `zed` | `ZedIndustries.Zed` | **Implemented.** Id checked against `microsoft/winget-pkgs`. |
| `logi-options+` | `Logitech.OptionsPlus` | **Implemented.** |
| `claude-code@latest` | `Anthropic.ClaudeCode` | **Implemented.** `Anthropic.ClaudeCode` has no separate stable/latest split like the two Homebrew casks - it's a single winget package bumped on every release. |
| `raycast` | `MSSTORE_PACKAGES` `9PFXXSHC64H3` (step 4) | **Implemented.** Raycast now ships for Windows, through the Microsoft Store only: raycast.com/windows redirects to Store id `9PFXXSHC64H3`, and the community winget repository has no Raycast package (no `manifests/r/Raycast`). Installed with `winget install --id 9PFXXSHC64H3 --source msstore`, unpinned. Replaces the earlier PowerToys substitute. Not executed on Windows by the author. |
| `thebrowsercompany-dia` (cask, unpinned) | Dia's own installer, `https://releases.diabrowser.com/windows/release/DiaInstaller.exe` (step 5) | **Implemented, fallback.** winget has no Dia package (`TheBrowserCompany` holds only `Arc`), so the script downloads the installer Dia publishes for Windows on diabrowser.com, from its stable "latest" URL, and runs it interactively because its silent flags are undocumented. Detection is an uninstall-registry entry named `Dia`, which is a guess; if the name differs the installer is just offered again on re-run. Not executed on Windows by the author. |
| `google-chrome` | `Google.Chrome` | **Implemented.** Both profiles. `chrome-devtools-axi` launches the installed Chrome stable channel by default (`CHROME_DEVTOOLS_AXI_CHANNEL=stable`), so no env var or path is set. Id verified against `microsoft/winget-pkgs` (`manifests/g/Google/Chrome`). Not executed on Windows by the author. |
| `tmux` | - | **Skipped.** Git for Windows ships no tmux and it needs a POSIX pty. WezTerm's own tabs and panes, plus herdr, cover the use. |
| `mas` | - | **Skipped.** macOS-only by definition. |
| `herdr` | - | **Deferred.** Upstream publishes macOS and Linux binaries only; Windows is a beta whose sole install path is an unpinned `irm https://herdr.dev/install.ps1 \| iex`. That is below the bar this repo holds remote installers to (see the `twgVersion` comment in `home.nix`), so the script prints the command instead of running it. Its `~/.config/herdr` config is linked either way. |
| `weaveworks/tap/gitops` | - | **Deferred.** No winget package, and Weaveworks wound down in 2024. `flux` covers the maintained part of that workflow. macOS `personal` only. |
| `gcx` (Homebrew core brew, Grafana CLI) | `go install github.com/grafana/gcx/cmd/gcx@v1.8.0` (step 7, `GCX_GO_PACKAGE`) | **Implemented**, `personal` only; `work` removes the brew and skips the `go install`. No winget package exists (`manifests/g/Grafana` is absent from `microsoft/winget-pkgs`). Upstream's release zip is not used because this repo prefers Go's checksum-verified module path. The pin is duplicated by hand from the Homebrew version; bump together. `go install` does not stamp `gcx version` via ldflags like the release build. The service account token is held in the OS credential store on both platforms. Windows path not executed by the author. |
| `datawire/blackbird/telepresence` | - | **Deferred.** macOS `personal` only. No winget package; the Windows install needs an elevated daemon service, so run Ambassador's own installer on demand. |
| cask `infinitary-labs/tap/infinitary` (Infinitary, the AI studio app) | - | **Deferred** on Windows, both profiles on macOS (installed from the project's own tap, `infinitary-labs/tap`, since homebrew-cask has no cask). No winget package exists (`microsoft/winget-pkgs` has no Infinitary manifest). The only Windows route is `Infinitary-<version>-windows-x64-setup.exe` from `infinitary-labs/infinitary-apps` releases, which the project says is not yet signed with a certificate Microsoft verifies, so it would be a pinned, unsigned installer that warns twice and does not update through winget. Revisit when a winget package or a signed installer exists. |
| brew `andrew-codes/tap/backroom` (ephemeral local VMs for agents) | - | **Deferred** on Windows, `work` only on macOS. Every macOS rebuild upgrades it to the version in the tap (`--upgrade-formulae` in `configuration.nix`); other brews stay at their installed version. No winget package exists (`microsoft/winget-pkgs` has no backroom manifest). The Windows route is `backroom_<version>_windows_amd64.zip` from `andrew-codes/backroom` releases, which needs a download step that also upgrades. |

## CLI toolchain (`home.packages`)

| macOS | Windows | Decision |
| --- | --- | --- |
| `ripgrep` | `BurntSushi.ripgrep.MSVC` | **Implemented.** |
| `fd` | `sharkdp.fd` | **Implemented.** |
| `eza` | `eza-community.eza` | **Implemented.** |
| `fzf` | `junegunn.fzf` | **Implemented.** |
| `jq` | `jqlang.jq` | **Implemented.** |
| `terminal-notifier` (Homebrew brew, not nixpkgs: the nixpkgs build is Intel-only) | - | **Skipped.** macOS-only; it posts to Notification Center. Used only by `fm-notify.sh` below. |
| `yq` | `MikeFarah.yq` | **Implemented.** |
| `lazygit` | `JesseDuffield.lazygit` | **Implemented.** |
| `neovim` | `Neovim.Neovim` | **Implemented.** |
| `tree-sitter` | `tree-sitter.tree-sitter-cli` | **Implemented.** CLI nvim-treesitter needs to build parsers (`home/.config/nvim`, used for MDX highlighting among others). |
| `uv` | `astral-sh.uv` | **Implemented.** |
| `shfmt` | `mvdan.shfmt` | **Implemented.** |
| `bash` (nixpkgs; nvim's bash debug adapter needs bash 4 or 5, macOS ships 3.2) | - | **Skipped** on Windows. The adapter is not registered there: it needs a Unix bash, and native Git Bash is not the WSL setup the adapter would call. **Deferred:** bash debugging on native Windows. |
| `dotnet-sdk_8` (nvim: OmniSharp) | `Microsoft.DotNet.SDK.8` | **Implemented.** Id verified against `microsoft/winget-pkgs`. Mason's OmniSharp build targets .NET 6, so the server config sets `DOTNET_ROLL_FORWARD=Major` to run it on the newer SDK. |
| `powershell` (nvim: PowerShell Editor Services) | `Microsoft.PowerShell` | **Implemented.** Id verified against `microsoft/winget-pkgs`. Installs `pwsh`; Windows PowerShell 5.1 is not enough for the server. |
| `python3` (nvim: mason.nvim installs `sqlfmt` and `debugpy` into per-tool venvs) | `Python.Python.3.13` | **Implemented.** Id verified against `microsoft/winget-pkgs`. Linux gets the same nixpkgs package, since Ubuntu's `python3` lacks `venv` until `python3-venv` is installed. |
| `unzip` (nvim: mason.nvim unpacks language server archives) | - | **Skipped** on macOS (ships `/usr/bin/unzip`) and Windows (mason uses PowerShell's `Expand-Archive`). **Implemented** on Linux through nixpkgs. |
| `shellcheck` | `koalaman.shellcheck` | **Implemented.** Id verified against `microsoft/winget-pkgs`. |
| `gh` | `GitHub.cli` | **Implemented.** |
| `kubectl` | `Kubernetes.kubectl` | **Implemented.** |
| `fluxcd` | `FluxCD.Flux` | **Implemented.** `personal` only. |
| `cloudflared` | `Cloudflare.cloudflared` | **Implemented.** `personal` only. Id verified against `microsoft/winget-pkgs`. Installs the command only: no platform registers a tunnel service, and `cloudflared tunnel login` is run by hand. |
| `terraform` | `Hashicorp.Terraform` | **Implemented.** |
| `volta` | `Volta.Volta` | **Implemented.** `VOLTA_HOME` is forced to `~/.volta` so one path works on both platforms. |
| `kubeseal` | GitHub release binary | **Implemented, fallback.** `personal` only. No winget package at all. The release is a single static binary, pinned by version in the script. |
| `font-hack-nerd-font` (cask) | GitHub release archive | **Implemented, fallback.** winget only carries `SourceFoundry.HackFonts`, which is plain Hack without the patched glyphs starship and eza need. |
| `ansible` | - | **Skipped.** Ansible does not support Windows as a control node. |
| `go` (`pkgs.go` in `home.packages`) | `GoLang.Go` | **Implemented** on both sides: a real toolchain on the user's PATH, which the Go CLIs below and Go projects need. macOS used to have go only inside home-manager activation. |

## Agent harness

| macOS | Windows | Decision |
| --- | --- | --- |
| `globalNpmPackages` via Volta's npm (`pi`, `gh-axi`, `chrome-devtools-axi`, `quota-axi`, `npm-axi`, `lavish-axi`, `tasks-axi`, `twg-axi`) | same list, same `--ignore-scripts` | **Implemented** (step 6). The list is duplicated from `home.nix` because Nix cannot evaluate here; bump both together. `@andrew-codes/twg-axi` is included; it needs the `twg` CLI, see the row below. `backpass` and its `acpx` dependency are deliberately excluded here: backpass's own README states it supports macOS and Linux only, with no Windows build, so both are skipped on `setup/windows.sh`. |
| `goPackages` (`treehouse`) | `go install`, same pinned tag | **Implemented** (step 7). If it needs cgo, `go install` fails and the script says which C toolchain to add. no-mistakes is no longer a Go package; see the `installNoMistakes` row. |
| pi extensions (`home/.pi/agent/settings.json`) | same file, linked | **Implemented.** pi installs them itself from the linked settings. |
| `~/.claude/settings.json` merge | same jq merge | **Implemented** (step 10), for the same reason: the AXI hook installers write into that file and their writes follow symlinks. |
| `~/.claude.json` MCP merge | same jq merge | **Implemented** (step 10). |
| AXI `setup hooks` | same | **Implemented** (step 11). |
| `twg` CLI (`twgVersion`) | `install.ps1` from Atlassian, run with `-Version` pinned to the same number (`TWG_VERSION` in `setup/windows.sh`; bump both) | **Implemented** (step 5). Atlassian's installation page lists Windows (x64, arm64) as supported and `SHA256SUMS-v1.4.4` publishes `twg-windows-x64-v1.4.4.exe` and `twg-windows-arm64-v1.4.4.exe`; `install.ps1` verifies the download against that file. Flags `-SkipLogin -SkipSkills -Yes` mirror the macOS activation script (no interactive OAuth, no skill files written through symlinks into this checkout, terms consent recorded), followed by `twg consent --agree`. Installs to `%LOCALAPPDATA%\Programs\twg\bin`. `twg login` is still a one-time manual step. Not executed on Windows by the author. |
| `@andrew-codes/twg-axi` | same entry in the Windows `GLOBAL_NPM_PACKAGES` | **Implemented** (step 6), alongside `twg` above. |
| Claude Code hooks running bash | `CLAUDE_CODE_GIT_BASH_PATH` | **Implemented.** Every hook here is a bash script; Claude Code on Windows needs to be told where bash is. Set in the user environment and in `~/.bashrc`. |

## Shell

macOS runs zsh; Windows runs bash, because that is what Git for Windows ships
and what HO-243 requires WezTerm to launch. `home/.bashrc` is the peer of
`programs.zsh` in `home.nix`.

| macOS | Windows | Decision |
| --- | --- | --- |
| zsh as login shell (`users.users.<user>.shell`) | bash via WezTerm's `default_prog` | **Implemented** in `home/.config/wezterm/wezterm.lua`, which resolves Git's `bash.exe` and starts it as a login shell. |
| `programs.starship` | `Starship.Starship` + `starship init bash` in `~/.bashrc` | **Implemented.** The prompt settings moved out of `home.nix` into a tracked `home/.config/starship.toml` that both platforms symlink, so one file gives both the same prompt. |
| zsh autosuggestions | readline history-search on Up/Down | **Implemented, weaker.** Full ghost-text needs `ble.sh`, a large third-party runtime; history-search covers the common case with what readline already has. |
| zsh syntax highlighting | - | **Skipped.** No bash equivalent without `ble.sh`. |
| oh-my-zsh `colored-man-pages` | `LESS_TERMCAP_*` | **Implemented.** |
| oh-my-zsh `sudo`, `pj`, `docker`, `yarn`, `encode64`, `eza`, `fluxcd`, `gh`, `git-escape-magic` | - | **Skipped.** (`fluxcd` is dropped on macOS for the `work` profile.) These are zsh plugins; the binaries they wrap are all installed, only the aliases and completions they add are missing. |
| `shellAliases` (`..`, `add`, `m`, `cc`, `co`, `zl`) | same aliases in `~/.bashrc` | **Implemented.** `zl` is the Dracula page's always-colored eza alias. |
| `OP_SERVICE_ACCOUNT_TOKEN` in `secretEnvVars` (personal profile only) | `SECRET_ENV_VARS` in `setup/windows.sh`, appended when `PROFILE` is `personal` | **Implemented.** Stubbed into `~/.env`, and the shells warn until it has a value. `cc` is the plain alias on every profile; nothing reads a keychain. |
| `EZA_COLORS` (Dracula, "universal" value) | page's Windows value, `setx` in `setup/windows.sh` plus `EZA_WINDOWS_ATTRIBUTES` and `EZA_ICONS_AUTO`, and exported in `~/.bashrc` | **Implemented.** Windows deliberately uses the page's shorter Windows set, not the macOS one. |
| `~/.env` sourcing + unset-secret warning | same in `~/.bashrc` | **Implemented.** |
| `home.sessionPath` (`~/.local/bin`, `~/.volta/bin`, `~/go/bin`) | same, re-added idempotently in `~/.bashrc` | **Implemented.** The *Windows* user PATH is deliberately left alone; winget and Volta manage their own entries. |
| `/opt/homebrew/bin` appended to `PATH` in `~/.zshenv` | - | **Skipped.** Homebrew is macOS-only. |
| `EDITOR`, `REPO_HOME`, `VOLTA_HOME` | same | **Implemented.** |
| `SSH_AUTH_SOCK` -> 1Password socket (macOS `personal` only) | - | **Skipped.** 1Password on Windows serves the OpenSSH agent named pipe, which Git's bundled ssh cannot speak. `.gitconfig.windows` routes git through the native `ssh.exe`, which finds the pipe with no variable set. |
| `bin-completion` via `bashcompinit` | sourced natively from `~/.config/bash/bin-completion` | **Implemented.** They were already bash `complete -F` scripts. |
| `home/bin/*` custom commands | same files, linked into `~/.local/bin` | **Implemented.** Their shebangs moved from zsh to bash so they run on both platforms; `aup` and `kaup` gained `netstat`/`taskkill` branches because Windows has no `lsof`. |

## Dotfiles and paths

All linked with native symlinks (step 2 ensures Developer Mode), so editing a
config in this repo takes effect with no rebuild - the same contract
`mkOutOfStoreSymlink` gives on macOS.

| Path | Windows | Decision |
| --- | --- | --- |
| `~/.config/wezterm`, `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.pi/agent/*` (except `agents/`), `~/.gitignore`, `~/.ssh/config`, `~/.config/mcp/mcp.json` | identical paths | **Implemented.** |
| `home.activation.installSubagents`: `setup/subagents.sh` generates `~/.claude/agents/<name>.md`, `~/.pi/agent/agents/<name>.md` and `~/.codex/agents/<name>.toml` from `subagents/<name>.md` plus `subagents/layers/<tool>.yaml` | `setup/windows.sh` step 8 runs the same script | **Implemented.** One bash script for both platforms. The source holds `name`, `description` and the prompt; each layer holds what differs per tool (Claude Code and pi name tools and models differently, Codex takes TOML, no tool list and no Anthropic model, so only `sandbox_mode`). `skip: true` in an agent's block keeps it out of that tool. Layers are YAML read with mikefarah `yq` (`pkgs.yq-go` on the activation PATH; `MikeFarah.yq` on Windows, where step 8 skips with a warning if `yq` is not yet on PATH). Only files the script generated (marker) are rewritten or removed; a same-named file that is not ours is left exactly as it is, counted in one summary line, never warned about per file. Codex skills need nothing extra: it reads `~/.agents/skills`, which both platforms populate. Windows path not executed by the author. |
| Hand-written skills `skills/<name>/` linked one by one into `~/.agents/skills` and `~/.claude/skills` (generated `home.file` entries in `home.nix`) | `setup/windows.sh` step 8 loops over the same directories with `link` | **Implemented.** The skill and subagent parent directories stay real on both platforms, because third-party installers (`npx skills`, `twg skills install`, pi packages) write into them and a directory symlink would send those writes into this tracked public checkout. Every step that writes into them runs after the links are in place (`linkGeneration` on macOS, after the stale-link removal on Windows). Step 8 replaces a whole-directory link from an earlier run, only when it points into this checkout. A skill deleted from the repo leaves a dangling link on Windows (macOS home-manager removes it); delete it by hand. Windows path not executed by the author. |
| `home.activation.installThirdPartySkills`: `setup/third-party-skills.sh` installs `third-party-skills.txt` (`<owner/repo> <git ref> <skill>`) with `npx skills@1.8.0 add owner/repo#ref -s skill -g`, and removes skills dropped from the list | `setup/windows.sh` step 8 runs the same script | **Implemented.** One bash script shared by both platforms. What was installed is recorded in `~/.local/state/devtools/third-party-skills`, so an unchanged manifest costs no network. Needs `npx`, which both platforms have by then. Windows path not executed by the author. |
| `twg` skills: `twg skills install --yes --agent claude` after the pinned `twg` is verified (the installer still gets `--skip-skills`) | same call after the pinned `twg` is verified | **Implemented.** The `twg-*` skills ship in the binary, so they follow the pinned version and are not in `third-party-skills.txt`. They land in the real `~/.agents/skills` and `~/.claude/skills`, not in this repo. Windows path not executed by the author. |
| `~/.config/1Password/ssh/agent.toml` | identical path | **Implemented.** `personal` only. |
| `~/.config/nvim` | `%LOCALAPPDATA%\nvim` | **Implemented, moved.** Neovim resolves `stdpath('config')` there on Windows. |
| `~/.config/zsh/bin-completion` | `~/.config/bash/bin-completion` | **Implemented, moved.** bash, not zsh. |
| `~/.config/herdr` | `~/.config/herdr` only | **Implemented, single link.** herdr's Windows config path is undocumented upstream, but the `%APPDATA%\herdr` candidate is deliberately not linked: `%APPDATA%\<app>` is where a Windows app writes runtime state, and those writes would follow the symlink into this tracked public checkout. If herdr turns out to read `%APPDATA%`, copy the config there rather than linking it. |
| `~/.claude/hooks/fm-notify.sh` (Notification hook that notifies only for the firstmate session; registered per project in the firstmate checkout, never globally) | - | **Skipped.** macOS-only: it needs `terminal-notifier` and WezTerm's macOS bundle id, and exits quietly on any other OS. It is deliberately not linked on Windows. The herdr `toast`/`sound` settings that silence every other sender live in `~/.config/herdr/config.toml`, which is linked on both platforms. |
| `home.activation.ensureGitconfig`: `setup/gitconfig.sh` makes `~/.gitconfig` the machine's own file, which includes `~/.gitconfig.shared` (link to `home/.gitconfig`) | `setup/windows.sh` step 8 links `~/.gitconfig.shared` and runs the same script | **Implemented.** `git config --global` and `gh auth login` write machine-specific paths into `~/.gitconfig`; through a link they would land in the tracked file and break the other platforms. The script replaces a link left by an earlier run, adds the include when it is missing and leaves the rest of the file alone, so a file that was there before setup stays instead of moving to `.bak`. The git config part of `setup/windows.sh` ran on Windows 11 in Git for Windows' bash, with a `gh` sign-in before and after. |
| `~/.gitconfig.os` | `home/.gitconfig.windows` (`personal`) or `home/.gitconfig.work` (`work`) | **Implemented.** Same include scheme as macOS. The file was `~/.gitconfig-os` (and `home/.gitconfig-*`) before the rename; step 8 removes a stale `~/.gitconfig-os` only when it is a link into this repo's `home/`, and otherwise warns and leaves it. |
| `~/.ssh/config-os` | `home/.ssh/config-windows` (`personal`) or `home/.ssh/config-work` (`work`) | **Implemented.** Same include scheme as macOS. |
| `~/.gitconfig.local` (untracked signing key and `user.email`) | same; on `personal` also `gpg.ssh.program` | **Implemented.** The tracked `.gitconfig` sets no `user.email`; step 14 prints a reminder with the `git config --file` command when the file lacks one. The 1Password signer path embeds the username, so the script resolves and writes it there rather than tracking it. `work` writes nothing there; the key is added by hand. |
| `~/.config/devtools/profile` (the recorded profile) | same | **Implemented.** Written by `setup/profile.sh`; outside the repo, never tracked. |
| `~/.claude/settings.json` | merged, not linked | **Implemented.** Same reason as macOS. |
| `~/.claude/themes/dracula.json` (Dracula theme, `dracula/claude-code-cli` pinned commit) | same path, copied | **Implemented, copied.** macOS uses `pkgs.fetchurl` with a fixed hash; Windows has no Nix, so step 8 downloads the same commit and verifies the same sha256 (bump both together). `theme` is set to `custom:dracula` in the shared `home/.config/.claude/settings.json`, which the step 10 merge applies on both platforms. |
| lazygit Dracula theme (`dracula/lazygit` pinned commit, `home/.config/lazygit/dracula.yml`) | `%APPDATA%\lazygit\config.yml`, merged | **Implemented, merged.** macOS merges into the path `lazygit -cd` reports (`~/Library/Application Support/lazygit` by default) in `home.activation.syncLazygitTheme`; Windows reads `%APPDATA%\lazygit`. Both use mikefarah `yq` to deep-merge with the repo winning, so other keys in the file survive. Not linked: it is app-owned state. Step 10 skips with a warning if `yq` is not yet on PATH. |
| `~/.pi/agent/themes/dracula.json` (Dracula theme, `dracula/pi-coding-agent` pinned commit) | same path, copied | **Implemented, copied.** macOS uses `pkgs.fetchurl` with a fixed hash; Windows step 8 downloads the same commit and verifies the same sha256 (bump both together). `theme` is set to `dracula` in the shared, linked `home/.pi/agent/settings.json`, so it arrives on both platforms. |

## System defaults (`system.defaults`)

| macOS | Windows | Decision |
| --- | --- | --- |
| `AppleInterfaceStyle = Dark` | `AppsUseLightTheme` / `SystemUsesLightTheme` = 0 | **Implemented.** |
| `AppleShowAllExtensions` | `HideFileExt` = 0 | **Implemented.** |
| `finder.CreateDesktop = false` | `HideIcons` = 1 | **Implemented.** |
| `KeyRepeat` / `InitialKeyRepeat` | `KeyboardSpeed` = 31, `KeyboardDelay` = 0 | **Implemented.** |
| `trackpad.Clicking = false` | `PrecisionTouchPad\TapsEnabled` = 0 | **Implemented.** No-op on a machine with no precision touchpad. |
| `dock.autohide` | - | **Deferred.** Taskbar auto-hide lives inside the `StuckRects3` binary blob; editing it by hand means rewriting an opaque byte and restarting Explorer. Not worth the fragility - toggle it in Settings. |
| `_HIHideMenuBar` | - | **Skipped.** Windows has no menu bar. |
| `finder.FXPreferredViewStyle = "Nlsv"` | - | **Deferred.** Explorer stores view style per folder in its Bags; there is no clean global equivalent. |
| Spotlight indexing off (`mdutil -i off`) | - | **Skipped.** The macOS line exists because Raycast replaces Spotlight. Windows Search also backs the Start menu, so disabling it costs more than it saves. |

## Known gaps and things to check on the real machine

Everything in this PR was written on macOS and could not be executed. In
priority order:

1. **Git upgrade under a live Git Bash.** Step 1 may fail to replace files this
   very session has open. The script detects that and prints the manual command;
   confirm which branch it takes.
2. **`go install` and cgo.** If `treehouse` pulls a cgo
   dependency, Go needs a C toolchain that Git for Windows does not ship.
3. **pi on Windows.** `@earendil-works/pi-coding-agent` installs from npm, but
   it is untested here.
4. **herdr's config path**, if herdr is installed by hand. Only `~/.config/herdr`
   is linked; if the Windows build reads `%APPDATA%\herdr` instead, copy the
   config there - never link it, or herdr's own state writes land in this repo.
5. **1Password `agent.toml`** (`personal` profile) names the `andrew-mbp` key
   item. Add this machine's item to `home/.config/1Password/ssh/agent.toml`.
6. **`core.editor = zed --wait`** in the shared `home/.gitconfig` assumes Zed,
   which both platforms now install. `home/bin/oproj` calls `code`, which
   neither installs. Open a new shell on Windows after setup so the `zed` shim
   is on PATH.
7. **The `work` profile on Windows** (`--profile work`) was only dry-read, like
   the rest. Check that the winget list loses exactly the ids in `WORK_OMIT_WINGET_PACKAGES`, that
   step 7 runs `setup/no-mistakes.sh` (the release `.zip` extracted with
   PowerShell, `~/go/bin/no-mistakes.exe` replaced; the macOS path was run, the
   Windows path handling - `cygpath`, `Expand-Archive`, replacing a running
   `.exe` - was not) and `setup/fork-tools.sh` (clones the firstmate fork), that steps 13 and 14 skip, that `~/.gitconfig.os` and `~/.ssh/config-os` end up
   pointing at the `-work` files, and that a commit signs once
   `~/.gitconfig.local` has a key -- with no `gpg.ssh.program`, git falls back
   to the `ssh-keygen` bundled with Git for Windows.

# Linux

Target: **Ubuntu 24.04 LTS on x86_64**, a development VM reached over SSH, with an
XFCE desktop and nothing else the macOS path assumes (no Homebrew, no App Store,
no Notification Center, no 1Password desktop app). Nix runs natively, so Linux
takes the macOS route where it can: the **same `home.nix`**, applied by
standalone home-manager (`flake.nix` `homeConfigurations.linux-<profile>`), plus
`setup/linux.sh` for what no Nix module does. `./setup.sh --profile personal`
(or `work`) dispatches to it, and it is idempotent.

**Nothing here has been executed on Linux.** It was written on macOS, where the
flake evaluates (`nix flake check --all-systems --no-build`, and `nix eval` of
both `activationPackage` derivations for x86_64-linux) but nothing builds or
activates. Treat the first run on a real VM as the test; the last section lists
what to watch.

## Decisions

| Question | Decision |
| --- | --- |
| Separate nixpkgs for Linux? | **Yes**: input `nixpkgs-linux` = `nixos-26.05`. The existing `nixpkgs` is the `nixpkgs-26.05-darwin` channel, which advances when the *macOS* jobs pass; nothing ties a given revision of it to finished Linux builds, so a Linux machine on it can silently miss the binary cache. `nixos-26.05` advances only after the Linux jobs pass. Same release, so versions stay close. Measured at lock time: the pinned darwin revision happens to hit the cache for 27 of 27 sampled x86_64-linux packages too, so this is a guarantee for later `flake update`s, not a fix for today. Only the unfree packages (terraform, codeql, 1password-cli) miss `cache.nixos.org` on either channel; Hydra does not build unfree packages, so the first switch downloads or compiles them. home-manager (`release-26.05`) is shared. |
| Which user and home directory? | **The machine's**, never baked in. `setup/linux.sh` takes them from `id -un` and the account database and exports `DEVTOOLS_USER` and `DEVTOOLS_HOME`; `flake.nix` reads them with `builtins.getEnv`, so the build runs with `--impure`. The flake's `user = "andrew"` is only the fallback for pure evaluation (`nix flake check`), where the environment is empty; home-manager's own activation refuses to run when `$USER` or `$HOME` differ from what was built, so a stale fallback fails loudly. The Mac script's rewrite of `flake.nix` is not copied: it would leave a tracked file dirty in a checkout that is meant to `git pull`. |
| 1Password on a headless VM | **A Linux-aware split in `profiles.nix`.** `onePassword` keeps meaning "this profile uses 1Password" (the `op` CLI, the `OP_SERVICE_ACCOUNT_TOKEN` stub). A new `onePasswordDesktop` (defaults to `onePassword`) means "the desktop app is the SSH agent and the commit signer", and `platforms.linux` forces it off for every profile (`overlayFor`). So on Linux, under both profiles: no `SSH_AUTH_SOCK` (setting it would shadow the agent the SSH client forwards, which is how the VM signs and reaches GitHub), no `agent.toml`, no `op-ssh-sign`, no `IdentityAgent`. Commit signing stays on and goes through `ssh-keygen -Y sign` and the forwarded agent, with the public key in `~/.gitconfig.local`. macOS evaluates to the same derivations as before (`nix eval` of all three `darwinConfigurations` outputs is byte-identical). |
| Rebuild command | **`devtools-rebuild` links to `setup/linux.sh`**, as it links to `setup/windows.sh` on Windows: re-running the setup script is the rebuild. `rebuild.sh` stays macOS-only (it is zsh and calls `darwin-rebuild`; a fresh Ubuntu has no zsh). |
| apt, Nix or release binary? | Nix for everything nixpkgs has at a current version; apt where the tool is a root daemon, a browser, or ships a signed repository of its own; a pinned, checksummed release binary where neither exists. Per tool below. |

## Platform machinery

| macOS | Linux | Decision |
| --- | --- | --- |
| Determinate Nix (`setup/macOS.sh` step 1) | `setup/linux.sh` step 1, the same installer | **Implemented.** Also sources Nix's profile script first when `nix` exists but this shell has not read it (Ansible, a non-login ssh command). |
| nix-darwin (`configuration.nix`) | - | **Skipped.** The OS is Ubuntu's. Only the user environment is declared, with standalone home-manager. |
| home-manager (`home.nix`) | `homeConfigurations.linux-<profile>`, same `home.nix`, applied by `setup/linux.sh` step 4 | **Implemented.** Run with the flake's own locked `home-manager` (`packages.x86_64-linux.home-manager`), `--impure` (see Decisions), and `-b bak` so a file it would overwrite is moved aside as `<name>.bak`, like the macOS module's `backupFileExtension`. |
| `flake.nix` `mac-<profile>` outputs | `linux-<profile>` outputs (no bare `linux` alias: nothing predates profiles here) | **Implemented.** |
| `~/.dotfiles` symlink | same (step 2) | **Implemented.** |
| `rebuild.sh` -> `devtools-rebuild` | `setup/linux.sh` -> `devtools-rebuild` | **Implemented.** See Decisions. |
| `setup.sh` dispatch | execs `setup/linux.sh` for Linux on x86_64 | **Implemented.** Other architectures still exit "Unsupported platform". |
| `setup/profile.sh` | same script | **Implemented.** |
| Step 3 of `macOS.sh`: rewrite `user =` and `uid =` in `flake.nix` | `DEVTOOLS_USER` / `DEVTOOLS_HOME` from the machine | **Implemented, different mechanism.** See Decisions. There is no `uid`: nothing on Linux needs one. |
| zsh as login shell (nix-darwin `users.users.<user>.shell`) | step 6: Ubuntu's `/usr/bin/zsh` (apt), set with `sudo chsh` | **Implemented.** home-manager never touches the account, and everything in `programs.zsh` is zsh, so without this an SSH login lands in bash. The apt zsh, not the Nix one, so the login shell cannot vanish with a rolled-back generation. Takes effect at the next login. |
| Homebrew + `nix-homebrew` (`brews`, `casks`) | nixpkgs, apt, or a release binary, per tool | **Implemented.** See the table below. |
| `brew trust` taps (`macOS.sh` step 4) | - | **Skipped.** Homebrew-only. |
| Mac App Store apps (`mas-apps.nix`, `mas`) | - | **Skipped.** No App Store. |
| `system.defaults` (dark mode, key repeat, dock, finder, menu bar, trackpad) | - | **Skipped.** All macOS settings. The XFCE desktop's own look is not managed here. |
| `postActivation` `mdutil -i off` (Spotlight off for Raycast) | - | **Skipped.** macOS only. |
| `postActivation` Rosetta 2 (for the CodeQL tracer) | - | **Skipped.** Apple silicon only; `platforms.linux` sets `rosetta = false`. CodeQL's tracer is native on x86_64 Linux. |
| `preActivation` swap of the `claude-code` cask for `claude-code@latest` | - | **Skipped.** Homebrew-only; the native installer has one channel (`latest`) and updates itself. |
| `postActivation` reminders for `~/.gitconfig.local` (signing key, `user.email`) | `setup/linux.sh` step 7 prints the same two boxes | **Implemented.** Never filled in. The signing-key box says the key is the *public* half of one in the forwarded agent. |
| `ensureEnvFile` stubs `~/.env` | same activation, unchanged | **Implemented.** Stubs `CONTEXT7_API_KEY`, `HA_TOKEN` and, for `personal`, `OP_SERVICE_ACCOUNT_TOKEN`, empty. `setup/linux.sh` ends by listing the keys still empty. |
| `twg login` (manual, by design) | printed at the end of the run | **Implemented.** Interactive browser OAuth, never run by setup. |

## Applications (`configuration.nix` casks and brews)

| macOS | Linux | Decision |
| --- | --- | --- |
| `herdr` (brew) | pinned release binary `herdr-linux-x86_64` into `~/.local/bin` (step 5, `HERDR_VERSION`, `HERDR_SHA256`) | **Implemented.** Not in nixpkgs (no `herdr` attribute). Upstream's release is a static binary (`static-pie`) and GitHub publishes its SHA-256, which matches the one in herdr's own manifest and what the script checks. Pinned to the version Homebrew ships. herdr updates itself, so an installed version at or above the pin is left alone instead of downgraded. Its `~/.config/herdr` is linked by `home.nix` as on macOS. |
| `tmux` (brew) | nixpkgs `tmux` | **Implemented.** `tmux-3.7b` on x86_64-linux. The macOS comment prefers Homebrew for its release cadence; there is no Homebrew here. |
| `gcx` (brew, `personal`) | `go install github.com/grafana/gcx/cmd/gcx@v1.8.0` in `installGoPackages` (`goPackages`, Linux only) | **Implemented**, `personal` only (`profiles.nix` `work.remove.goPackages`). nixpkgs has a `gcx` at 0.2.14 while upstream is at 1.10.0, so it is not used. Same pin and mechanism as Windows (`GCX_GO_PACKAGE`); bump all three together. Built for linux/amd64 with `CGO_ENABLED=0` to confirm it needs no C toolchain; Go fetches the `go1.27.x` toolchain it requires on its own. |
| `weaveworks/tap/gitops` (brew, `personal`) | nixpkgs `weave-gitops` (the binary is `gitops`) | **Implemented**, `personal` only (`profiles.nix` `work.remove.packages`). Available at 0.38.0, unlike Windows where nothing packages it. |
| `datawire/blackbird/telepresence` (brew, `personal`) | nixpkgs `telepresence2` | **Implemented**, `personal` only. 2.27.3. Its root daemon starts through `sudo` the first time it connects; not exercised here. |
| `terminal-notifier` | - | **Skipped.** It posts to macOS Notification Center, and only `fm-notify.sh` uses it. That hook is not linked on Linux either (see below). |
| `mas` | - | **Skipped.** macOS-only by definition. |
| `google-chrome` (cask) | apt: Google's `.deb` (step 3) | **Implemented.** From apt, not Nix, on purpose: `chrome-devtools-axi` launches the installed *stable* channel and has no fallback, and nixpkgs' `google-chrome` is a Nix-store repackaging that trails the channel and sits outside the system's libraries, AppArmor profile and updater. The `.deb` is Google's documented install; its own postinst adds Google's apt repository and key, so later updates arrive through `apt upgrade`. Both profiles. |
| `docker-desktop` (cask) | apt: Docker Engine from Docker's repository (`docker-ce`, `docker-ce-cli`, `containerd.io`, buildx and compose plugins) | **Implemented, different product.** Docker Desktop is a Mac/Windows VM wrapper; on Linux the engine is the thing. Root daemon plus a system service, so apt, from Docker's own signed repository, following Docker's documented steps. The key's fingerprint (`9DC858229FC7DD38854AE2D88D81803C0EBFCD88`) is checked before it is trusted; Docker's current install page publishes no fingerprint, so that pin is the key as served on 2026-12-14, not independently confirmed, and a rotated key makes this step warn until the pin is updated. Adds the user to the `docker` group, which is root-equivalent: the same trust as the passwordless sudo this account already has. Takes effect at the next login. |
| `claude-code@latest` (cask) | Anthropic's native installer (step 5), `https://claude.ai/install.sh latest` | **Implemented.** Chosen from Anthropic's setup docs (`code.claude.com/docs/en/setup`): the native installer is the one route that updates itself in the background, needs no root, runs non-interactively and checks the binary against Anthropic's published checksum. The docs say apt, Homebrew and WinGet installs do not self-update, and an apt upgrade needs root, so it could never run unattended. Not nixpkgs' `claude-code` (2.1.223 at lock time): a frozen copy of an agent that releases weekly. Lands in `~/.local/bin/claude`, already on PATH. The script installs it once and leaves a present binary alone, so a re-run does nothing; `claude update` forces an update. Step 8 checks that `claude` is on PATH and the run exits 1 if it is not. Both profiles. |
| Codex CLI | OpenAI's standalone installer (step 5), `https://chatgpt.com/codex/install.sh`, **personal profile only** | **Implemented.** Chosen from OpenAI's install docs (`developers.openai.com/codex/cli`) and the repo README: the standalone `curl ... \| sh` installer is listed first for macOS and Linux, runs non-interactively, needs no Node, checks the archive against the release's SHA-256 manifest and writes `~/.local/bin/codex` plus state under `~/.codex`. Not nixpkgs' `codex` (0.146.0 at lock time, upstream 0.177.4). Not `npm install -g @openai/codex`: that is a shared `home.nix` list, so it would change macOS. The docs give the same installer as the update command, so setup installs once and leaves a present binary alone; re-run the installer to update. It adds a PATH line to a shell profile only when `~/.local/bin` is missing from PATH, which step 4 rules out. Step 8 checks that `codex` is on PATH. |
| `zed` | - | **Skipped.** A GUI editor on a VM that is used over SSH, and nixpkgs names its binary `zeditor`, not `zed`, so `core.editor = zed --wait` would not resolve. `home/.gitconfig.linux` sets `core.editor = nvim` instead (`EDITOR` is already `nvim`). |
| `lens` | - | **Skipped.** A GUI Kubernetes IDE; nixpkgs' copy (`lens`, 2024.11.261604) is a year-old AppImage repackage, and `kubectl` is installed. Revisit if it is wanted on the VM. |
| `codeql` (cask, `personal`) | nixpkgs `codeql` | **Implemented**, `personal` only. 2.25.4, unfree (downloaded, not built, on first switch). No Rosetta needed. |
| `font-hack-nerd-font` (cask) | nixpkgs `nerd-fonts.hack` + `fonts.fontconfig.enable` | **Implemented.** Both profiles. The fonts land in the profile and fontconfig is pointed at them; macOS keeps the cask because its font system never indexes a home-manager copy. |
| `wezterm` (cask) | - | **Skipped.** A terminal emulator for a desktop session; `~/.config/wezterm` is not linked either. |
| `1password` (cask) | - | **Skipped.** No desktop app on the VM; see Decisions. |
| `1password-cli` (cask, `personal`) | nixpkgs `_1password-cli` | **Implemented**, `personal` only (gated by `onePassword`). The `op` CLI and a service-account token work headless. 2.34.0, unfree. |
| `raycast`, `thebrowsercompany-dia`, `logi-options+`, `claude` (desktop), `chatgpt` | - | **Skipped.** macOS apps with no Linux build wanted here. `home.activation.buildDiaSkills` is macOS-only for the same reason. |
| `infinitary-labs/tap/infinitary` | - | **Skipped.** The VM's Infinitary is installed by home-ops (its `.deb`, pinned and checksummed, with the desktop and polkit it needs), not by devtools. |
| `andrew-codes/tap/backroom` (brew, `work`) | - | **Deferred.** Not in nixpkgs. The Linux route is `backroom_<version>_linux_amd64.tar.gz` from `andrew-codes/backroom` releases, which needs a download step that also upgrades. |

## CLI toolchain (`home.packages`)

| macOS | Linux | Decision |
| --- | --- | --- |
| everything in `home.packages` (`ripgrep` ... `go`) | the same list, from nixpkgs | **Implemented.** Unchanged, one `home.nix`. `work` still drops `kubeseal`, `fluxcd` and `cloudflared`. |
| - | `tmux`, `weave-gitops`, `telepresence2`, `codeql`, `nerd-fonts.hack`, `_1password-cli` | **Implemented.** The `lib.optionals isLinux` block in `home.nix`: what macOS gets from Homebrew, taken from nixpkgs. |

## Agent harness

| macOS | Linux | Decision |
| --- | --- | --- |
| `globalNpmPackages` via Volta | same activation, unchanged | **Implemented.** All ten, including `backpass` and `acpx` (backpass's README lists macOS and Linux). Every package needs Node >= 22.19 at most; Volta's `install node` fetches the current LTS. |
| `goPackages` (`treehouse`) | same, plus `gcx` (above) | **Implemented.** `installGoPackages` keeps `/usr/bin` off the PATH on Linux (that ordering exists for Xcode's clang) and sets `CGO_ENABLED=0`; both modules were built that way for linux/amd64. |
| `installNoMistakes` | same | **Implemented.** `no-mistakes-v0.1.0-linux-amd64.tar.gz` and its `checksums.txt` entry exist on the fork's release. |
| `installForkTools` (`work`) | same | **Implemented.** |
| `installTwg`, `installTwgSkills` | same | **Implemented.** Atlassian's installer supports Linux, and `SHA256SUMS-v1.4.4` lists `twg-linux-x64-v1.4.4`. |
| `installSubagents`, `installThirdPartySkills`, `syncClaudeMcp`, `syncClaudeSettings`, `installAxiAgentHooks` | same | **Implemented.** Shell and `jq`/`yq`, all from the Nix PATH. |
| `home/.config/.claude/settings.json` carried a `SessionStart` hook with an absolute `/Users/andrew/.volta/...` path | the entry is removed | **Fixed.** That path exists on one Mac; on Linux it is a failing hook at every session start. `installAxiAgentHooks` writes the machine's own `lavish-axi` entry after the merge (and `tasks-axi`'s), so macOS and Windows end up with the same hooks (per the tools' documented behaviour; not re-run here). |
| `syncLazygitTheme` | same | **Implemented.** It asks `lazygit -cd` for the config directory rather than assuming macOS's `~/Library/Application Support`, so it lands in `~/.config/lazygit` on Linux with no change; only its comment was macOS-specific. |
| `~/.claude/hooks/fm-notify.sh` | - | **Skipped.** Not linked, as on Windows: macOS-only (it needs `terminal-notifier`). |

## Shell and dotfiles

| macOS | Linux | Decision |
| --- | --- | --- |
| Shared zsh settings, `programs.starship`, oh-my-zsh, aliases, `~/.env` loader, `home.sessionPath` | same | **Implemented.** Unchanged. |
| `/opt/homebrew/bin` appended to `PATH` in `~/.zshenv` | - | **Skipped.** Linux does not use Homebrew. |
| `SSH_AUTH_SOCK` -> 1Password socket (`personal`) | - | **Skipped** under both profiles. It would shadow the forwarded agent. |
| `~/.1password/agent.sock` link, `~/.config/1Password/ssh/agent.toml` | - | **Skipped.** Desktop agent only (`onePasswordDesktop`). |
| `~/.gitconfig.shared` -> `home/.gitconfig`, included by the machine's own `~/.gitconfig` (`setup/gitconfig.sh`) | same | **Implemented.** Same link and activation step. home-ops only pulls devtools when the checkout is clean, so gh's sign-in must not write into it. |
| `~/.gitconfig.os` -> `.gitconfig.macos` / `.gitconfig.work` | `home/.gitconfig.linux`, **both** profiles | **Implemented.** The selector in `home.nix` is now an explicit table per OS (`gitconfigOs`, `sshConfigOs`) instead of "macOS, else Windows", so Linux cannot fall through to the Windows files. The profile does not choose on Linux: no 1Password desktop either way. The file sets `core.editor = nvim` (see `zed`) and nothing 1Password. |
| `~/.ssh/config-os` -> `config-macos` / `config-work` | `home/.ssh/config-linux`, both profiles | **Implemented.** Empty: no `IdentityAgent`, so ssh uses the forwarded agent. |
| `~/.gitconfig.local` | same | **Implemented.** Untracked, never written. |
| `devtools-rebuild` | see Decisions | **Implemented.** |

## To check on a real machine

`./setup.sh --profile personal` was run twice, back to back, as a non-root user with passwordless sudo, in a throwaway `ubuntu:24.04` amd64 container on a Mac (Docker; Nix installed with `--init none` and `filter-syscalls = false`). Both runs exited 0. The first installed Nix, Chrome, Docker Engine and zsh from apt, applied `linux-personal` and installed herdr, Claude Code and Codex. The second printed no download or apt work and every step 8 check passed. The work profile was evaluated (`nix eval` of its `activationPackage`) but not run. What a container cannot show:

1. A real login: the `chsh` step did set `/usr/bin/zsh` in the container's passwd entry, but nobody logged in afterwards. `docker ps` without sudo, the docker group and `~/.env` being sourced need a fresh login.
2. Whether the apt steps behave without a terminal when sudo needs a password (they are skipped with a warning; not exercised).
3. `chrome-devtools-axi` against the apt Chrome with no display attached.
4. Commit signing through a forwarded agent, from an SSH session that forwards one: `git commit -S` with `user.signingkey` set in `~/.gitconfig.local`.
5. `home-manager`'s `reloadSystemd` step with a real user systemd session (the container has none, and it only warned).
6. Fonts: `fc-list` lists Hack Nerd Font in the container, so fontconfig finds it; the XFCE terminal's font setting is not covered.
7. Docker's repository key: the pinned fingerprint is the key as served on 2026-12-14, which Docker's page does not publish.
