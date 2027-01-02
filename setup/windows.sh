#!/usr/bin/env bash
#
# First-time bootstrap and re-runnable rebuild for Windows.
#
# Peer of setup/macOS.sh, but it carries more. On macOS, nix-darwin and
# home-manager own package installs, dotfile symlinks, activation scripts and
# system defaults, so setup/macOS.sh only has to bootstrap them. Nix has no
# native Windows support, so everything configuration.nix and home.nix do over
# there is done directly here.
#
# setup/windows-parity.md maps every macOS entry to what this script does --
# or deliberately does not do -- about it. Keep it in step with this file.
#
# Runs in Git for Windows' bash. Re-running is the supported way to apply
# changes: every step is a no-op once it has been done, and this file is
# symlinked onto PATH as `devtools-rebuild`, the same name macOS uses for
# rebuild.sh.

set -euo pipefail

# The repo root, one level up from this script's own directory. Resolved
# through the symlink first, the same thing rebuild.sh's ${0:A:h} does on
# macOS: the supported way to re-run this is ~/.local/bin/devtools-rebuild,
# which is a link to this file, and a plain dirname would land in ~/.local.
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"

# Cheap guard, because getting this wrong is silent and destructive: Step 3
# would repoint ~/.dotfiles at the wrong directory and Step 8 would then
# replace every correct dotfile symlink with a dangling one.
if [ ! -f "$SCRIPT_DIR/setup/windows.sh" ]; then
  echo "Error: could not locate the repo root (resolved $SCRIPT_DIR)." >&2
  exit 1
fi

# Which profile this machine uses: --profile, else the recorded one, else
# personal. setup/profile.sh owns the rules and the validation, and records the
# choice when --profile is given. A rejected value stops the run here, before
# anything is installed.
PROFILE="$("$SCRIPT_DIR/setup/profile.sh" "$@")"

# ---------------------------------------------------------------------------
# What gets installed.
#
# These lists are this file's answer to configuration.nix (homebrew.brews and
# .casks) and home.nix (home.packages, globalNpmPackages, goPackages,
# secretEnvVars). The declaration lives here; the steps below are only the
# mechanism.
#
# The npm, Go and secret lists are duplicated from home.nix on purpose -- Nix
# cannot evaluate on Windows, so there is nothing to import. Bump both when you
# bump either; home.nix carries a comment pointing back here.
#
# The lists below are the `personal` profile: everything. The `work` profile is
# the same minus what profiles.nix removes, repeated by hand in the block after
# them for the same reason. Nothing here is added for either profile.
# ---------------------------------------------------------------------------

# winget ids, each verified against the microsoft/winget-pkgs manifests. The
# comment on each line names the macOS entry it stands in for.
WINGET_PACKAGES=(
  Git.Git                 # kept current by Step 1; listed so a machine that
                          # somehow lacks it still gets it
  wez.wezterm             # cask wezterm
  AgileBits.1Password     # cask 1password
  AgileBits.1Password.CLI # cask 1password-cli
  Docker.DockerDesktop    # cask docker-desktop
  Mirantis.Lens           # cask lens
  ZedIndustries.Zed       # cask zed; core.editor = zed --wait
  Logitech.OptionsPlus    # cask logi-options+
  Anthropic.ClaudeCode    # cask claude-code@latest
  Google.Chrome           # cask google-chrome; the browser chrome-devtools-axi launches
  Anthropic.Claude        # cask claude (Claude Desktop); personal only
  OpenAI.Codex            # cask codex (Codex CLI); personal only
  BurntSushi.ripgrep.MSVC # pkgs.ripgrep
  sharkdp.fd              # pkgs.fd
  eza-community.eza       # pkgs.eza
  junegunn.fzf            # pkgs.fzf
  jqlang.jq               # pkgs.jq
  MikeFarah.yq            # pkgs.yq
  JesseDuffield.lazygit   # pkgs.lazygit
  Neovim.Neovim           # pkgs.neovim
  tree-sitter.tree-sitter-cli # pkgs.tree-sitter; nvim-treesitter needs it to build parsers
  astral-sh.uv            # pkgs.uv
  mvdan.shfmt             # pkgs.shfmt
  Microsoft.DotNet.SDK.8  # pkgs.dotnet-sdk_8; OmniSharp (nvim, via mason) needs an SDK
  Microsoft.PowerShell    # pkgs.powershell (pwsh); PowerShell Editor Services (nvim) runs on it
  Python.Python.3.13      # pkgs.python3; mason.nvim builds a venv per Python-based tool
  koalaman.shellcheck     # pkgs.shellcheck
  GitHub.cli              # pkgs.gh
  Kubernetes.kubectl      # pkgs.kubectl
  FluxCD.Flux             # pkgs.fluxcd
  Cloudflare.cloudflared  # pkgs.cloudflared; personal only
  Hashicorp.Terraform     # pkgs.terraform
  Volta.Volta             # pkgs.volta
  GoLang.Go               # pkgs.go on macOS; the Go CLIs need a real toolchain on PATH
  Starship.Starship       # programs.starship
)

# Microsoft Store ids, installed through winget's `msstore` source. Raycast
# ships for Windows only through the Store (raycast.com/windows links to
# https://get.microsoft.com/installer/download/9PFXXSHC64H3); the community
# winget repository has no Raycast package.
MSSTORE_PACKAGES=(
  9PFXXSHC64H3            # cask raycast
)

# Pinned, because winget has no package for either. See Step 5.
HACK_NERD_FONT_VERSION="3.5.1" # https://github.com/ryanoasis/nerd-fonts/releases
KUBESEAL_VERSION="0.41.2"      # https://github.com/bitnami-labs/sealed-secrets/releases
# Keep in step with twgVersion in home.nix. Installed by Atlassian's install.ps1,
# which checks the binary against the published SHA256SUMS-v<version> file.
TWG_VERSION="1.4.4" # https://developer.atlassian.com/cloud/twg-cli/getting-started/installation/

# The `work` profile's overlay (profiles.nix, work.remove and onePassword = false).
# Only the pieces that exist on Windows are here: gitops, telepresence, the
# Mac App Store app and the zsh plugin have no Windows counterpart to drop.
# gcx is the exception: a `go install` in Step 7, guarded by PROFILE.
WORK_OMIT_WINGET_PACKAGES=(
  AgileBits.1Password     # cask 1password
  AgileBits.1Password.CLI # cask 1password-cli
  Anthropic.Claude        # cask claude
  OpenAI.Codex            # cask codex
  FluxCD.Flux             # pkgs.fluxcd
  Cloudflare.cloudflared  # pkgs.cloudflared
)
# gcx (Grafana CLI) has no winget package, so Windows builds it with `go install`
# at a pinned tag. Personal only (profiles.nix: work removes the gcx brew).
# Version matches the Homebrew formula; bump when it moves.
GCX_GO_PACKAGE="github.com/grafana/gcx/cmd/gcx@v1.8.0" # https://github.com/grafana/gcx/releases

# Everything 1Password-shaped that is not a winget package, and the pinned
# kubeseal download. 1 = this profile gets it.
WITH_1PASSWORD=1 # agent.toml link, OpenSSH client pin, op-ssh-sign signer
WITH_KUBESEAL=1  # pkgs.kubeseal
# 0 = no firstmate checkout from here. 1 = firstmate from the andrew-codes
# fork's main (profiles.nix: forkTools), done by setup/fork-tools.sh in Step 7.
WITH_FORK_TOOLS=0
if [ "$PROFILE" = work ]; then
  WITH_1PASSWORD=0
  WITH_KUBESEAL=0
  WITH_FORK_TOOLS=1
  PROFILE_WINGET_PACKAGES=()
  for _id in "${WINGET_PACKAGES[@]}"; do
    _omit=0
    for _omitted in "${WORK_OMIT_WINGET_PACKAGES[@]}"; do
      [ "$_id" = "$_omitted" ] && _omit=1
    done
    [ "$_omit" -eq 1 ] || PROFILE_WINGET_PACKAGES+=("$_id")
  done
  unset _id _omit _omitted
else
  PROFILE_WINGET_PACKAGES=("${WINGET_PACKAGES[@]}")
fi

# Mirrors globalNpmPackages in home.nix.
GLOBAL_NPM_PACKAGES=(
  "@earendil-works/pi-coding-agent@^1.5.2"
  "gh-axi@^0.1.51"
  "chrome-devtools-axi@^0.1.46"
  "quota-axi@^0.1.69"
  "npm-axi@^0.1.1"
  "lavish-axi@^0.1.96"
  "tasks-axi@^0.2.6"
  "@andrew-codes/twg-axi@^0.2.2"
)
# backpass and its acpx dependency are macOS/Linux only per backpass's own
# README, so they are deliberately excluded here -- see the globalNpmPackages
# row in setup/windows-parity.md.

# Mirrors axiAmbientContextTools in home.nix.
AXI_AMBIENT_CONTEXT_TOOLS=(lavish-axi tasks-axi)

# Mirrors goPackages in home.nix.
GO_PACKAGES=(
  "github.com/kunchenguid/treehouse/v3@v3.1.8"
)

# Mirrors noMistakesVersion in home.nix. The release binary comes from the
# andrew-codes fork, via setup/no-mistakes.sh (Step 7).
NO_MISTAKES_VERSION="0.1.0" # https://github.com/andrew-codes/no-mistakes/releases

# Mirrors secretEnvVars in home.nix.
SECRET_ENV_VARS=(
  CONTEXT7_API_KEY # mcp.json: context7 headers
  HA_TOKEN # read from the environment by a tool, not an MCP server
)
# Personal profile only (home.nix: overlay.onePassword): the read-only
# 1Password service account token for the agents vault.
if [ "$PROFILE" = personal ]; then
  SECRET_ENV_VARS+=(OP_SERVICE_ACCOUNT_TOKEN)
fi

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Anything worth telling the captain about at the end rather than losing in
# several hundred lines of install output.
WARNINGS=()

warn() {
  WARNINGS+=("$1")
  echo "    WARNING: $1" >&2
}

# Windows programs get their arguments mangled by the MSYS runtime: a bare
# `/f` looks like an absolute POSIX path and is rewritten to a drive path.
# MSYS_NO_PATHCONV=1 turns that off for one command, which is what every
# reg.exe / cmd.exe call below needs.
win() {
  MSYS_NO_PATHCONV=1 "$@"
}

# `test -x` does not know about the implicit .exe suffix that MSYS applies when
# it actually runs a command, so check for both spellings.
have_file() {
  [ -f "$1" ] || [ -f "$1.exe" ] || [ -f "$1.cmd" ]
}

# The Git Bash launcher, as a Windows path. Not `command -v bash`: that resolves
# to Git\usr\bin\bash.exe, the raw MSYS shell, where Git\bin\bash.exe is the
# wrapper that sets MSYSTEM and the right PATH. Which prefix it lives under
# depends on whether Git was installed machine-wide or per-user.
git_bash_path() {
  local root candidate
  for root in "${ProgramW6432:-}" "${ProgramFiles:-}" "${LOCALAPPDATA:-}\\Programs"; do
    [ -n "$root" ] || continue
    candidate="$(cygpath -u "$root" 2>/dev/null)/Git/bin/bash.exe"
    if [ -f "$candidate" ]; then
      cygpath -w "$candidate"
      return 0
    fi
  done
  cygpath -w "$(command -v bash)"
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

case "${OSTYPE:-}" in
msys* | cygwin*) ;;
*)
  echo "Error: setup/windows.sh has to run from Git for Windows' bash." >&2
  echo "Detected OSTYPE='${OSTYPE:-unset}'." >&2
  exit 1
  ;;
esac

if ! command -v winget >/dev/null 2>&1; then
  echo "Error: winget is not on PATH." >&2
  echo "It ships with Windows 11 as App Installer. Install or update it from" >&2
  echo "the Microsoft Store ('App Installer'), then re-run this script." >&2
  exit 1
fi

LOCALAPPDATA_DIR="$(cygpath -u "${LOCALAPPDATA:?LOCALAPPDATA is not set}")"

TMP_ROOT="$(mktemp -d)"
cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT

echo "==> Profile: $PROFILE"
echo "    Setup takes about 15 to 20 minutes on a fresh machine; the long quiet stretches are expected."

echo "==> Step 1: latest Git for Windows"
# The ticket's one hard requirement about Git: ensure the latest is installed
# on every run, without reinstalling when it is already current.
#
# winget's exit status is not the signal to read here. `winget upgrade` exits
# non-zero both when there is nothing to do and when something went wrong, so
# judge on git's own version instead and only inspect the log to tell those two
# cases apart.
GIT_VERSION_BEFORE="$(git --version 2>/dev/null || echo "unknown")"
GIT_UPGRADE_LOG="$TMP_ROOT/git-upgrade.log"
winget upgrade --id Git.Git --exact --silent \
  --accept-package-agreements --accept-source-agreements \
  --disable-interactivity >"$GIT_UPGRADE_LOG" 2>&1 || true
GIT_VERSION_AFTER="$(git --version 2>/dev/null || echo "unknown")"

if [ "$GIT_VERSION_BEFORE" != "$GIT_VERSION_AFTER" ]; then
  echo "    upgraded: $GIT_VERSION_BEFORE -> $GIT_VERSION_AFTER"
elif grep -qiE "no (applicable|available|newer|installed)" "$GIT_UPGRADE_LOG"; then
  # "no installed package" is in that list because a Git installed outside
  # winget is invisible to `winget upgrade`. Step 4 installs Git.Git for real in
  # that case, which registers it, so the next run of this step can upgrade it.
  echo "    already current ($GIT_VERSION_AFTER)"
else
  # Most likely cause: the installer could not replace files that this very
  # Git Bash session has open. Not fatal -- the rest of the setup is still
  # worth doing -- but say so loudly and repeat it in the summary.
  tail -n 5 "$GIT_UPGRADE_LOG" >&2 || true
  warn "Git for Windows may be out of date ($GIT_VERSION_AFTER). Close every Git Bash and WezTerm window, then run: winget upgrade --id Git.Git -e"
fi

echo "==> Step 2: native symlink capability"
# Every dotfile below is a symlink into this repo, which is what makes editing
# a config here take effect with no rebuild -- the same contract home.nix's
# mkOutOfStoreSymlink gives on macOS. Windows only lets an unprivileged user
# create symlinks when Developer Mode is on, so establish that first and fail
# early rather than half-way through linking.
#
# MSYS would otherwise silently fall back to copying files, which would break
# edit-in-place and let a later run clobber edits; nativestrict makes it fail
# instead.
can_symlink() {
  local probe="$TMP_ROOT/symlink-probe"
  rm -rf "$probe" "$probe.link"
  mkdir -p "$probe"
  MSYS=winsymlinks:nativestrict ln -s "$probe" "$probe.link" 2>/dev/null
}

if can_symlink; then
  echo "    already allowed"
else
  echo "    not allowed yet; enabling Developer Mode (expect one UAC prompt)"
  DEV_MODE_PS1="$TMP_ROOT/enable-developer-mode.ps1"
  cat >"$DEV_MODE_PS1" <<'PS1'
$key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
New-Item -Path $key -Force | Out-Null
Set-ItemProperty -Path $key -Name AllowDevelopmentWithoutDevLicense -Value 1 -Type DWord
PS1
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
    "Start-Process -Verb RunAs -Wait -FilePath powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','$(cygpath -w "$DEV_MODE_PS1")'" \
    >/dev/null 2>&1 || true

  # The flag is read when CreateSymbolicLinkW is called, not at logon, so it
  # takes effect for the very next attempt.
  if can_symlink; then
    echo "    enabled"
  else
    echo "Error: cannot create symbolic links." >&2
    echo "Turn on Settings > System > For developers > Developer Mode (or run" >&2
    echo "this script from an elevated Git Bash) and try again." >&2
    exit 1
  fi
fi

echo "==> Step 3: symlink this repo to ~/.dotfiles"
# Same indirection macOS uses: every link below points through ~/.dotfiles, so
# the recorded path is identical on both platforms and moving the checkout only
# needs this one link repointed.
DOTFILES="$HOME/.dotfiles"
if [ -L "$DOTFILES" ]; then
  rm -f "$DOTFILES"
elif [ -e "$DOTFILES" ]; then
  echo "Error: $DOTFILES exists and is not a symlink. Move it aside first." >&2
  exit 1
fi
MSYS=winsymlinks:nativestrict ln -s "$SCRIPT_DIR" "$DOTFILES"

# Now that ~/.dotfiles exists, define the linker the dotfile step uses.
link() {
  local target="$1" link_path="$2"
  mkdir -p "$(dirname "$link_path")"

  if [ -L "$link_path" ]; then
    # Compare where it actually resolves rather than the stored string: MSYS
    # records native symlinks with a Windows path, so the raw readlink output
    # never matches the POSIX path handed in here.
    if [ "$(readlink -f "$link_path" 2>/dev/null)" = "$(readlink -f "$target" 2>/dev/null)" ]; then
      return 0
    fi
    rm -f "$link_path"
  elif [ -e "$link_path" ]; then
    # Something real is already there. Move it aside rather than destroy it --
    # the same contract as home-manager.backupFileExtension = "bak" in
    # flake.nix.
    echo "    backing up $link_path -> $link_path.bak"
    rm -rf "$link_path.bak"
    mv "$link_path" "$link_path.bak"
  fi

  MSYS=winsymlinks:nativestrict ln -s "$target" "$link_path"
}

# Remove $1 only if it is a symlink resolving into directory $2. Anything else
# at $1 (a regular file, or a link pointing elsewhere) is left and warned about.
remove_stale_link() {
  local stale="$1" repo_dir="$2" resolved
  if [ -L "$stale" ]; then
    resolved="$(readlink -f "$stale" 2>/dev/null || true)"
    case "$resolved" in
      "$(readlink -f "$repo_dir")"/*)
        rm -f "$stale"
        echo "    removed stale link $stale (-> $resolved)"
        ;;
      *)
        warn "$stale is a link to $resolved, not into $repo_dir; left alone. It is no longer used (renamed to ${stale%-os}.os)"
        ;;
    esac
  elif [ -e "$stale" ]; then
    warn "$stale is a regular file, not a link into $repo_dir; left alone. It is no longer used (renamed to ${stale%-os}.os)"
  fi
}

echo "==> Step 4: applications and CLI tools (winget)"
# Install-if-missing, never force-upgrade. That matches macOS, where brew
# bundle installs what is missing and leaves installed versions alone
# (homebrew.onActivation.upgrade is off; backroom, macOS only, is the one
# exception), and it is what keeps a re-run fast.
for id in "${PROFILE_WINGET_PACKAGES[@]}"; do
  if winget list --id "$id" --exact --accept-source-agreements >/dev/null 2>&1; then
    echo "    $id (installed)"
    continue
  fi
  echo "    $id (installing)"
  if ! winget install --id "$id" --exact --silent \
    --accept-package-agreements --accept-source-agreements \
    --disable-interactivity; then
    warn "winget could not install $id"
  fi
done

# Store apps. Unpinned like everything above: the Store keeps them current.
for id in "${MSSTORE_PACKAGES[@]}"; do
  if winget list --id "$id" --exact --source msstore --accept-source-agreements >/dev/null 2>&1; then
    echo "    $id (installed)"
    continue
  fi
  echo "    $id (installing from the Microsoft Store)"
  if ! winget install --id "$id" --exact --source msstore --silent \
    --accept-package-agreements --accept-source-agreements \
    --disable-interactivity; then
    warn "winget could not install the Microsoft Store app $id"
  fi
done

# Docker Desktop's backend is WSL2, and winget only installs the app. Without
# WSL, its first launch shows a "WSL not installed" dialog. Install WSL with no
# distribution: Docker brings its own, and the dev environment itself stays
# native. Docker Desktop is never started from here.
echo "    WSL (Docker Desktop backend)"
# wsl.exe prints UTF-16, so strip the NULs before matching; a non-zero exit is
# also treated as "not installed" (the stub on a fresh machine exits non-zero).
if wsl_status="$(wsl.exe --status 2>&1 | tr -d '\000')" &&
  ! printf '%s' "$wsl_status" | grep -qiE 'not installed|is not enabled|wsl --install'; then
  echo "    WSL (installed)"
else
  echo "    WSL (installing without a distribution; expect one UAC prompt)"
  if powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
    "Start-Process -Verb RunAs -Wait -FilePath wsl.exe -ArgumentList '--install','--no-distribution'" \
    >/dev/null 2>&1; then
    warn "WSL was installed for Docker Desktop; reboot Windows before starting Docker Desktop"
  else
    warn "could not install WSL; run 'wsl --install --no-distribution' from an elevated shell, then reboot (Docker Desktop needs it)"
  fi
fi

# winget puts its shims in %LOCALAPPDATA%\Microsoft\WinGet\Links and adds that
# directory to the *Windows* user PATH. This bash process inherited its PATH
# long before any of that happened, so the rest of this run would not see the
# tools it just installed. Go and Volta ship MSIs that add their own entries,
# with the same problem.
PROGRAM_FILES_DIR="$(cygpath -u "${ProgramFiles:-C:\\Program Files}")"
for dir in \
  "$LOCALAPPDATA_DIR/Microsoft/WinGet/Links" \
  "$PROGRAM_FILES_DIR/Go/bin" \
  "$PROGRAM_FILES_DIR/Volta" \
  "$LOCALAPPDATA_DIR/Volta/bin"; do
  if [ -d "$dir" ]; then
    case ":$PATH:" in
    *":$dir:"*) ;;
    *) PATH="$dir:$PATH" ;;
    esac
  fi
done
export PATH

echo "==> Step 5: tools winget cannot deliver"
# winget first is the rule; these two are the exceptions, and each says why.

# The Hack Nerd Font: winget carries SourceFoundry.HackFonts, which is plain
# Hack without the patched glyphs. starship's prompt and eza's icons both need
# the Nerd Font variant, so take it from the upstream release instead.
FONT_DIR="$LOCALAPPDATA_DIR/Microsoft/Windows/Fonts"
if compgen -G "$FONT_DIR/HackNerdFont-*.ttf" >/dev/null; then
  echo "    Hack Nerd Font (installed)"
else
  echo "    Hack Nerd Font (installing v$HACK_NERD_FONT_VERSION)"
  FONT_ZIP="$TMP_ROOT/Hack.zip"
  FONT_EXTRACT="$TMP_ROOT/hack-nerd-font"
  if curl -fsSL --retry 2 -o "$FONT_ZIP" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/v${HACK_NERD_FONT_VERSION}/Hack.zip"; then
    mkdir -p "$FONT_EXTRACT" "$FONT_DIR"
    # Git Bash's tar cannot read zip archives; PowerShell's Expand-Archive is
    # always present and can.
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
      "Expand-Archive -LiteralPath '$(cygpath -w "$FONT_ZIP")' -DestinationPath '$(cygpath -w "$FONT_EXTRACT")' -Force" \
      >/dev/null 2>&1 || true

    FONTS_INSTALLED=0
    for ttf in "$FONT_EXTRACT"/*.ttf; do
      [ -f "$ttf" ] || continue
      base="$(basename "$ttf")"
      cp -f "$ttf" "$FONT_DIR/$base"
      # Copying the file is enough for WezTerm, which scans the per-user font
      # directory itself; the registry entry is what makes the font show up in
      # every other Windows application.
      win reg.exe add "HKCU\\Software\\Microsoft\\Windows NT\\CurrentVersion\\Fonts" \
        /v "${base%.ttf} (TrueType)" /t REG_SZ \
        /d "$(cygpath -w "$FONT_DIR/$base")" /f >/dev/null
      FONTS_INSTALLED=$((FONTS_INSTALLED + 1))
    done

    if [ "$FONTS_INSTALLED" -eq 0 ]; then
      warn "the Hack Nerd Font archive extracted no .ttf files; WezTerm will fall back to a system font"
    else
      echo "    installed $FONTS_INSTALLED font files"
    fi
  else
    warn "could not download the Hack Nerd Font; WezTerm will fall back to a system font"
  fi
fi

# kubeseal: no winget package at all, and the upstream release is a single
# static binary, so drop it next to the other user-scoped commands. The work
# profile does not get it.
KUBESEAL_BIN="$HOME/.local/bin/kubeseal"
if [ "$WITH_KUBESEAL" -eq 0 ]; then
  echo "    kubeseal (skipped: not part of the $PROFILE profile)"
elif have_file "$KUBESEAL_BIN" && "$KUBESEAL_BIN" --version 2>/dev/null | grep -q "$KUBESEAL_VERSION"; then
  echo "    kubeseal (installed)"
else
  echo "    kubeseal (installing v$KUBESEAL_VERSION)"
  KUBESEAL_TGZ="$TMP_ROOT/kubeseal.tar.gz"
  if curl -fsSL --retry 2 -o "$KUBESEAL_TGZ" \
    "https://github.com/bitnami-labs/sealed-secrets/releases/download/v${KUBESEAL_VERSION}/kubeseal-${KUBESEAL_VERSION}-windows-amd64.tar.gz"; then
    mkdir -p "$HOME/.local/bin"
    # Never fatal: a changed archive layout must not take the whole setup down.
    tar -xzf "$KUBESEAL_TGZ" -C "$HOME/.local/bin" kubeseal.exe ||
      warn "kubeseal v$KUBESEAL_VERSION downloaded but kubeseal.exe was not where expected in the archive"
  else
    warn "could not download kubeseal v$KUBESEAL_VERSION"
  fi
fi

# twg: Atlassian publishes Windows x64 and arm64 binaries and an install.ps1
# for them. The installer is run with an explicit -Version, so it fetches the
# versioned binary and refuses to install it unless its SHA-256 matches the
# entry in Atlassian's SHA256SUMS-v<version> -- the same guarantee home.nix
# relies on. It lands in %LOCALAPPDATA%\Programs\twg\bin and adds that to the
# user PATH. Flags mirror home.nix's installTwg: -SkipLogin because login is an
# interactive browser OAuth flow (run `twg login` once by hand), -SkipSkills
# because the skills are installed explicitly below (`twg skills install`, on
# every run), and -Yes, which the installer only honours alongside those two, to
# record terms consent without a prompt.
TWG_DIR="$LOCALAPPDATA_DIR/Programs/twg/bin"
TWG_BIN="$TWG_DIR/twg.exe"
if [ -f "$TWG_BIN" ] && "$TWG_BIN" -v 2>/dev/null | head -n1 | grep -qF "$TWG_VERSION"; then
  echo "    twg (installed)"
else
  echo "    twg (installing v$TWG_VERSION)"
  TWG_PS1="$TMP_ROOT/twg-install.ps1"
  if curl -fsSL --retry 2 -o "$TWG_PS1" https://teamwork-graph.atlassian.com/cli/install.ps1; then
    # Never fatal, same as home.nix: an Atlassian outage must not take the
    # whole setup down. Judged on the binary below, not on the exit status.
    powershell.exe -NoProfile -ExecutionPolicy Bypass \
      -File "$(cygpath -w "$TWG_PS1")" \
      -Version "$TWG_VERSION" -SkipLogin -SkipSkills -Yes </dev/null || true
  fi
fi
if [ -f "$TWG_BIN" ] && "$TWG_BIN" -v 2>/dev/null | head -n1 | grep -qF "$TWG_VERSION"; then
  # Re-running --agree is a no-op; it covers an install that predates -Yes.
  "$TWG_BIN" consent --agree >/dev/null 2>&1 || true
  # Step 6's twg-axi needs twg on PATH for its own checks in this session.
  PATH="$TWG_DIR:$PATH"
  export PATH
else
  warn "twg $TWG_VERSION is not installed; Atlassian tooling will be unavailable"
fi

# Dia: the Browser Company's browser. winget carries only its predecessor Arc,
# not Dia, so take Dia's own installer from the stable "latest" URL on its
# download page (diabrowser.com, "Download Dia for Windows"). Unpinned on
# purpose: that URL always serves the current release, and Dia updates itself.
# The installer's silent flags are undocumented, so it runs interactively
# rather than with guessed ones. "Installed" is an uninstall-registry entry
# whose DisplayName is Dia.
DIA_INSTALLER_URL="https://releases.diabrowser.com/windows/release/DiaInstaller.exe"
if powershell.exe -NoProfile -Command \
  "if (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object DisplayName -eq 'Dia') { exit 0 } else { exit 1 }" \
  >/dev/null 2>&1; then
  echo "    Dia (installed)"
elif curl -fsSL --retry 2 -o "$TMP_ROOT/DiaInstaller.exe" "$DIA_INSTALLER_URL"; then
  echo "    Dia (running its installer)"
  "$TMP_ROOT/DiaInstaller.exe" || warn "Dia's installer exited with an error"
else
  warn "could not download Dia's installer from $DIA_INSTALLER_URL"
fi

echo "==> Step 6: Node toolchain and global agent CLIs"
# Volta defaults to %LOCALAPPDATA%\Volta on Windows. Point it at ~/.volta
# instead so one path works on both platforms -- home.nix, the shell configs
# and the shared session-start hook all reach for $VOLTA_HOME/bin.
VOLTA_HOME="$HOME/.volta"
export VOLTA_HOME
VOLTA_HOME_WIN="$(cygpath -w "$VOLTA_HOME")"
CURRENT_VOLTA_HOME="$(powershell.exe -NoProfile -Command \
  "[Environment]::GetEnvironmentVariable('VOLTA_HOME','User')" 2>/dev/null | tr -d '\r')"
if [ "$CURRENT_VOLTA_HOME" != "$VOLTA_HOME_WIN" ]; then
  # Windows-native processes (Volta's own shims, anything launched outside
  # bash) read this from the user environment, not from ~/.bashrc.
  win setx VOLTA_HOME "$VOLTA_HOME_WIN" >/dev/null
  echo "    set user VOLTA_HOME=$VOLTA_HOME_WIN"
fi
PATH="$VOLTA_HOME/bin:$PATH"
export PATH

# Dracula for eza (https://draculatheme.com/eza). Windows-native processes
# (PowerShell, cmd) read the user environment, not ~/.bashrc, so set the page's
# three values there; home/.bashrc exports the same ones for bash.
for _eza_var in \
  'EZA_COLORS=da=2;34:xx=95:ur=36:su=95:sf=36:pi=96' \
  'EZA_WINDOWS_ATTRIBUTES=short' \
  'EZA_ICONS_AUTO=always'; do
  _eza_name="${_eza_var%%=*}"
  _eza_value="${_eza_var#*=}"
  _eza_current="$(powershell.exe -NoProfile -Command \
    "[Environment]::GetEnvironmentVariable('$_eza_name','User')" 2>/dev/null | tr -d '\r')"
  if [ "$_eza_current" != "$_eza_value" ]; then
    win setx "$_eza_name" "$_eza_value" >/dev/null
    echo "    set user $_eza_name=$_eza_value"
  fi
done
unset _eza_var _eza_name _eza_value _eza_current

if have_file "$VOLTA_HOME/bin/npm" || command -v npm >/dev/null 2>&1; then
  echo "    node (installed)"
elif command -v volta >/dev/null 2>&1; then
  echo "    node (installing latest LTS via volta)"
  volta install node || warn "volta could not install node"
else
  warn "volta is not on PATH; skipped Node and every global npm CLI"
fi

if have_file "$VOLTA_HOME/bin/npm"; then
  NPM="$VOLTA_HOME/bin/npm"
elif command -v npm >/dev/null 2>&1; then
  NPM="$(command -v npm)"
else
  NPM=""
fi
if [ -n "$NPM" ]; then
  for pkg in "${GLOBAL_NPM_PACKAGES[@]}"; do
    # Each entry is a semver range; npm no-ops when the installed version
    # already satisfies it, so this is both the install and the upgrade path.
    # --ignore-scripts skips install-time lifecycle scripts, a common
    # supply-chain vector, exactly as home.nix does.
    echo "    npm -g $pkg"
    "$NPM" install -g --ignore-scripts "$pkg" >/dev/null ||
      warn "npm could not install $pkg"
  done
fi

echo "==> Step 7: Go CLIs and no-mistakes"
if command -v go >/dev/null 2>&1; then
  mkdir -p "$HOME/go/bin"
  # go.exe is a native Windows program, and MSYS rewrites arguments that look
  # like paths but never environment variables -- so GOBIN has to be handed
  # over already in Windows form or Go writes to a "C:\c\Users\..." of its own
  # invention.
  GOBIN_WIN="$(cygpath -w "$HOME/go/bin")"
  for pkg in "${GO_PACKAGES[@]}"; do
    echo "    go install $pkg"
    # Pinned @<tag> refs go through Go's module system, which verifies against
    # sum.golang.org -- the reason home.nix prefers this over each project's
    # own unpinned curl | sh installer.
    GOBIN="$GOBIN_WIN" go install "$pkg" ||
      warn "go install $pkg failed; if it needs cgo, install a C toolchain (winget install MSYS2.MSYS2) and re-run"
  done
  if [ "$PROFILE" = personal ]; then
    echo "    go install $GCX_GO_PACKAGE"
    GOBIN="$GOBIN_WIN" go install "$GCX_GO_PACKAGE" ||
      warn "go install $GCX_GO_PACKAGE failed; gcx needs a recent Go (go.mod requires 1.27.3), update GoLang.Go and re-run"
  fi
else
  warn "go is not on PATH; skipped treehouse and gcx"
fi

# no-mistakes: the fork's release binary, checksum-verified, into ~/go/bin.
# Needs no Go toolchain. Exit status 1 means it warned; the text is above.
bash "$SCRIPT_DIR/setup/no-mistakes.sh" --version "$NO_MISTAKES_VERSION" --bindir "$HOME/go/bin" ||
  warn "setup/no-mistakes.sh could not install no-mistakes $NO_MISTAKES_VERSION; see the messages above"

# The work profile's firstmate, from the andrew-codes fork. It clones to
# ~/developer/firstmate and fast-forwards it (refusing, with a warning, a
# checkout with local work). Exit status 3 means it warned about something; the
# text is above.
if [ "$WITH_FORK_TOOLS" -eq 1 ]; then
  echo "    firstmate from the andrew-codes fork (main)"
  _fork_status=0
  bash "$SCRIPT_DIR/setup/fork-tools.sh" || _fork_status=$?
  [ "$_fork_status" -eq 0 ] ||
    warn "setup/fork-tools.sh finished with status $_fork_status; see the messages above (a refused checkout is left untouched)"
  unset _fork_status
fi

echo "==> Step 8: dotfiles"
# The Windows half of home.nix's home.file block. Every path that differs from
# macOS says why on the spot.

# Directories.
link "$DOTFILES/home/.config/wezterm" "$HOME/.config/wezterm"
# Skills are linked one by one, not as whole directories, so the directories
# stay real: `npx skills`, `twg skills install` and pi packages write
# third-party skills and subagents into them, and through a directory symlink
# those writes would land in this tracked, public checkout. Mirrors the
# generated home.file entries in home.nix. pi and Codex read ~/.agents/skills;
# Claude Code reads ~/.claude/skills. Subagents are generated, not linked (see
# setup/subagents.sh below); their directories are only made real here.
for _d in "$HOME/.agents/skills" "$HOME/.claude/skills" "$HOME/.pi/agent/agents" "$HOME/.claude/agents"; do
  # A link left by an earlier version of this script points at the whole
  # directory; replace it with a real one. Only a link into this checkout goes.
  [ ! -L "$_d" ] || remove_stale_link "$_d" "$DOTFILES"
  mkdir -p "$_d"
done
for _s in "$DOTFILES"/skills/*/; do
  _s="$(basename "$_s")"
  link "$DOTFILES/skills/$_s" "$HOME/.agents/skills/$_s"
  link "$DOTFILES/skills/$_s" "$HOME/.claude/skills/$_s"
done
unset _d _s
# Everything from here to the end of this block writes into those directories, so
# it must come after the stale whole-directory links above are gone: until then a
# write follows the old link into this checkout.
# The twg-* skills ship inside the binary, so they follow the pinned version.
if [ -f "$TWG_BIN" ]; then
  "$TWG_BIN" skills install --yes --agent claude >/dev/null 2>&1 ||
    warn "twg skills install failed; the twg-* skills may be missing or stale"
fi
# Third-party skills, at the refs pinned in third-party-skills.txt. Needs npx.
bash "$SCRIPT_DIR/setup/third-party-skills.sh" --manifest "$DOTFILES/third-party-skills.txt" ||
  warn "setup/third-party-skills.sh finished with warnings; see the messages above"
# Neovim on Windows resolves stdpath('config') to %LOCALAPPDATA%\nvim, not
# ~/.config/nvim, so this is the one config directory that moves.
link "$DOTFILES/home/.config/nvim" "$LOCALAPPDATA_DIR/nvim"
# The completions are bash `complete -F` scripts. macOS loads them into zsh
# through bashcompinit from ~/.config/zsh/bin-completion; bash reads them
# natively from here.
link "$DOTFILES/home/bin-completion" "$HOME/.config/bash/bin-completion"
# herdr's config location on Windows is not documented upstream, and its
# Windows build is a beta. Only the XDG path macOS uses is linked. The
# %APPDATA%\herdr link is deliberately not created: %APPDATA%\<app> is where a
# Windows app writes runtime state, and a third-party write through an
# out-of-store symlink lands in this tracked public checkout -- the pattern
# AGENTS.md warns about. If herdr on Windows turns out to read %APPDATA%
# instead, copy the config there; never link it.
link "$DOTFILES/home/.config/herdr" "$HOME/.config/herdr"

# Files.
link "$DOTFILES/home/.pi/agent/themes/rose-pine-moon.json" "$HOME/.pi/agent/themes/rose-pine-moon.json"
link "$DOTFILES/home/.pi/agent/models.json" "$HOME/.pi/agent/models.json"
link "$DOTFILES/home/.pi/agent/settings.json" "$HOME/.pi/agent/settings.json"
link "$DOTFILES/home/.pi/agent/extensions/terminal-status-title.js" "$HOME/.pi/agent/extensions/terminal-status-title.js"
link "$DOTFILES/home/.pi/agent/extensions/axi-ambient-context.js" "$HOME/.pi/agent/extensions/axi-ambient-context.js"
link "$DOTFILES/home/.pi/agent/hook/hooks.yaml" "$HOME/.pi/agent/hook/hooks.yaml"
link "$DOTFILES/home/.pi/agent/hook/session-start.sh" "$HOME/.pi/agent/hook/session-start.sh"
link "$DOTFILES/home/AGENTS.md" "$HOME/.claude/CLAUDE.md"
link "$DOTFILES/home/AGENTS.md" "$HOME/.codex/AGENTS.md"
# Every harness's subagents, generated from subagents/ and its per-tool layers
# (Claude Code and pi take markdown with different model and tool names, Codex
# takes TOML). The layers are YAML, read with mikefarah yq. Exit status 3 means a
# source was skipped.
if ! command -v yq >/dev/null 2>&1; then
  warn "yq is not on PATH (open a new shell after the winget installs); skipped the subagents"
else
  bash "$SCRIPT_DIR/setup/subagents.sh" --source "$DOTFILES/subagents" --home "$HOME" ||
    warn "setup/subagents.sh finished with warnings; see the messages above"
fi
link "$DOTFILES/home/gitignore" "$HOME/.gitignore"
link "$DOTFILES/home/.gitconfig" "$HOME/.gitconfig.shared"
# ~/.gitconfig itself is never linked: tools write this machine's paths into it.
bash "$SCRIPT_DIR/setup/gitconfig.sh" --home "$HOME" ||
  warn "setup/gitconfig.sh failed (see above). If git is missing the shared settings, run it again."
# ~/.gitconfig.os used to be ~/.gitconfig-os. Drop the old link, but only when
# it is a link into this repo's home/; a regular file or a link elsewhere is the
# user's, so warn and leave it.
remove_stale_link "$HOME/.gitconfig-os" "$DOTFILES/home"
link "$DOTFILES/home/.ssh/config" "$HOME/.ssh/config"
# The 1Password halves of git's and ssh's config. A profile without 1Password
# links the empty -work files instead of leaving the paths alone, so a link left
# by an earlier `personal` run stops pointing at 1Password's signer and
# core.sshCommand pin.
if [ "$WITH_1PASSWORD" -eq 1 ]; then
  link "$DOTFILES/home/.gitconfig.windows" "$HOME/.gitconfig.os"
  link "$DOTFILES/home/.ssh/config-windows" "$HOME/.ssh/config-os"
  link "$DOTFILES/home/.config/1Password/ssh/agent.toml" "$HOME/.config/1Password/ssh/agent.toml"
else
  link "$DOTFILES/home/.gitconfig.work" "$HOME/.gitconfig.os"
  link "$DOTFILES/home/.ssh/config-work" "$HOME/.ssh/config-os"
fi
link "$DOTFILES/home/.config/mcp/mcp.json" "$HOME/.config/mcp/mcp.json"
link "$DOTFILES/home/.config/starship.toml" "$HOME/.config/starship.toml"
# bash is the shell here, so these two stand in for programs.zsh in home.nix.
link "$DOTFILES/home/.bash_profile" "$HOME/.bash_profile"
link "$DOTFILES/home/.bashrc" "$HOME/.bashrc"
# Dracula theme for Claude Code (needs >= 2.1.118). home.nix fetches it with
# pkgs.fetchurl; Windows has no Nix, so download the same pinned revision and
# verify the same hash. A copy, not a link: the theme is not a repo file.
# Keep DRACULA_CLAUDE_REV and DRACULA_CLAUDE_SHA256 in step with home.nix.
DRACULA_CLAUDE_REV=5e7044877a25296e7f4fc8ec9a4bd0ea5a8cafb8
DRACULA_CLAUDE_SHA256=cc1186bfb974ed3c38220d11d36bb0efb06ffe521371e43167c387de8b7f0521
DRACULA_CLAUDE_DEST="$HOME/.claude/themes/dracula.json"
if [ -f "$DRACULA_CLAUDE_DEST" ] &&
  [ "$(sha256sum "$DRACULA_CLAUDE_DEST" | cut -d' ' -f1)" = "$DRACULA_CLAUDE_SHA256" ]; then
  echo "    Claude Code Dracula theme (installed)"
elif curl -fsSL --retry 2 -o "$TMP_ROOT/dracula-claude.json" \
  "https://raw.githubusercontent.com/dracula/claude-code-cli/$DRACULA_CLAUDE_REV/Dracula.json" &&
  [ "$(sha256sum "$TMP_ROOT/dracula-claude.json" | cut -d' ' -f1)" = "$DRACULA_CLAUDE_SHA256" ]; then
  mkdir -p "$(dirname "$DRACULA_CLAUDE_DEST")"
  cp -f "$TMP_ROOT/dracula-claude.json" "$DRACULA_CLAUDE_DEST"
  echo "    Claude Code Dracula theme (installed $DRACULA_CLAUDE_REV)"
else
  warn "could not download or verify the Claude Code Dracula theme; skipped"
fi
# Dracula theme for pi, selected by "theme" in the linked home/.pi/agent/settings.json.
# Same pinned-copy approach as above; keep in step with home.nix.
DRACULA_PI_REV=4636a603d3c96395732a73ac84d1e7dee1368a55
DRACULA_PI_SHA256=6428542d6f4de5e872ef8d6b5a3b50c725f3a7b7f06fdc805c8ad80ce4ef1372
DRACULA_PI_DEST="$HOME/.pi/agent/themes/dracula.json"
if [ -f "$DRACULA_PI_DEST" ] &&
  [ "$(sha256sum "$DRACULA_PI_DEST" | cut -d' ' -f1)" = "$DRACULA_PI_SHA256" ]; then
  echo "    pi Dracula theme (installed)"
elif curl -fsSL --retry 2 -o "$TMP_ROOT/dracula-pi.json" \
  "https://raw.githubusercontent.com/dracula/pi-coding-agent/$DRACULA_PI_REV/dracula.json" &&
  [ "$(sha256sum "$TMP_ROOT/dracula-pi.json" | cut -d' ' -f1)" = "$DRACULA_PI_SHA256" ]; then
  mkdir -p "$(dirname "$DRACULA_PI_DEST")"
  cp -f "$TMP_ROOT/dracula-pi.json" "$DRACULA_PI_DEST"
  echo "    pi Dracula theme (installed $DRACULA_PI_REV)"
else
  warn "could not download or verify the pi Dracula theme; skipped"
fi
# Re-running this script is the rebuild, so devtools-rebuild points at it
# rather than at rebuild.sh (which is zsh and darwin-rebuild only).
link "$DOTFILES/setup/windows.sh" "$HOME/.local/bin/devtools-rebuild"

# The custom commands, one link each, exactly as home.nix does it.
for script in "$SCRIPT_DIR"/home/bin/*; do
  name="$(basename "$script")"
  # profiles.nix `remove.bin`: k8s needs the personal 1Password vault, so the
  # work profile does not get it.
  if [ "$PROFILE" = work ] && [ "$name" = k8s ]; then
    continue
  fi
  link "$DOTFILES/home/bin/$name" "$HOME/.local/bin/$name"
done

# Claude Code on Windows needs to be told where bash is before it will run a
# bash hook -- and every hook in this repo is a bash script.
CLAUDE_BASH="$(git_bash_path)"
CURRENT_CLAUDE_BASH="$(powershell.exe -NoProfile -Command \
  "[Environment]::GetEnvironmentVariable('CLAUDE_CODE_GIT_BASH_PATH','User')" 2>/dev/null | tr -d '\r')"
if [ "$CURRENT_CLAUDE_BASH" != "$CLAUDE_BASH" ]; then
  win setx CLAUDE_CODE_GIT_BASH_PATH "$CLAUDE_BASH" >/dev/null
  echo "    set user CLAUDE_CODE_GIT_BASH_PATH=$CLAUDE_BASH"
fi

echo "==> Step 9: secrets file"
# Mirrors home.activation.ensureEnvFile: stub every key without touching a
# value that is already set, so adding a key later tops the file up.
ENV_FILE="$HOME/.env"
if [ ! -e "$ENV_FILE" ]; then
  install -m 600 /dev/null "$ENV_FILE"
  {
    echo "# Secrets sourced by bash on startup. Never commit this file."
    echo "# Quote values containing spaces or shell metacharacters."
    echo
  } >>"$ENV_FILE"
fi
for var in "${SECRET_ENV_VARS[@]}"; do
  if ! grep -q "^$var=" "$ENV_FILE"; then
    echo "$var=" >>"$ENV_FILE"
    echo "    stubbed $var in ~/.env -- set its value"
  fi
done

echo "==> Step 10: Claude Code settings and MCP servers"
# Both merges exist for the same reason they do in home.nix: these two files
# are not exclusively ours. ~/.claude.json also holds auth, history and
# per-project state, and ~/.claude/settings.json is written by the AXI
# `setup hooks` commands in Step 11, whose writes would follow a symlink
# straight into this public repo.
if ! command -v jq >/dev/null 2>&1; then
  warn "jq is not on PATH; skipped the Claude Code settings and MCP merges"
else
  CLAUDE_SETTINGS="$HOME/.claude/settings.json"
  SETTINGS_SRC="$SCRIPT_DIR/home/.config/.claude/settings.json"
  mkdir -p "$HOME/.claude"
  if [ -L "$CLAUDE_SETTINGS" ]; then
    rm -f "$CLAUDE_SETTINGS"
  fi
  CURRENT_SETTINGS="$TMP_ROOT/claude-settings-current.json"
  if [ -f "$CLAUDE_SETTINGS" ]; then
    cp "$CLAUDE_SETTINGS" "$CURRENT_SETTINGS"
  else
    echo '{}' >"$CURRENT_SETTINGS"
  fi
  # `.[0] * .[1]` deep-merges with this repo winning, so settings Claude Code
  # writes itself survive. hooks.SessionStart is an array, so it is replaced
  # outright and Step 11 puts the AXI entries back.
  if jq -s '.[0] * .[1]' "$CURRENT_SETTINGS" "$SETTINGS_SRC" >"$TMP_ROOT/claude-settings.json"; then
    mv "$TMP_ROOT/claude-settings.json" "$CLAUDE_SETTINGS"
    echo "    merged ~/.claude/settings.json"
  else
    warn "jq merge failed; left ~/.claude/settings.json unchanged"
  fi

  CLAUDE_JSON="$HOME/.claude.json"
  MCP_SRC="$HOME/.config/mcp/mcp.json"
  if [ -f "$CLAUDE_JSON" ] && [ -f "$MCP_SRC" ]; then
    if jq --slurpfile mcp "$MCP_SRC" \
      '.mcpServers = ((.mcpServers // {}) + $mcp[0].mcpServers)' \
      "$CLAUDE_JSON" >"$TMP_ROOT/claude.json"; then
      mv "$TMP_ROOT/claude.json" "$CLAUDE_JSON"
      echo "    merged MCP servers into ~/.claude.json"
    else
      warn "jq merge failed; left ~/.claude.json unchanged"
    fi
  fi
fi

# Dracula theme for lazygit (dracula/lazygit at f60ffa9e53d011739d86f0dcb681efacf3bc3cfb,
# kept verbatim in home/.config/lazygit/dracula.yml, as home.nix's
# syncLazygitTheme does). Merged into lazygit's own config rather than linked:
# lazygit reads %APPDATA%\lazygit\config.yml on Windows, and %APPDATA%\<app>
# is app-owned state. mikefarah yq `*` deep-merges with the repo winning and
# keeps the user's other keys; theme arrays are replaced.
LAZYGIT_THEME_SRC="$SCRIPT_DIR/home/.config/lazygit/dracula.yml"
if ! command -v yq >/dev/null 2>&1; then
  warn "yq is not on PATH (open a new shell after the winget installs); skipped the lazygit theme merge"
else
  LAZYGIT_DIR="${APPDATA:+$(cygpath -u "$APPDATA")/lazygit}"
  LAZYGIT_DIR="${LAZYGIT_DIR:-$HOME/AppData/Roaming/lazygit}"
  LAZYGIT_CONFIG="$LAZYGIT_DIR/config.yml"
  mkdir -p "$LAZYGIT_DIR"
  if [ -L "$LAZYGIT_CONFIG" ]; then
    rm -f "$LAZYGIT_CONFIG"
  fi
  LAZYGIT_CURRENT="$TMP_ROOT/lazygit-current.yml"
  if [ -f "$LAZYGIT_CONFIG" ]; then
    cp "$LAZYGIT_CONFIG" "$LAZYGIT_CURRENT"
  else
    : >"$LAZYGIT_CURRENT"
  fi
  # shellcheck disable=SC2016 # $i is yq syntax
  if yq eval-all '. as $i ireduce ({}; . * $i)' "$LAZYGIT_CURRENT" "$LAZYGIT_THEME_SRC" >"$TMP_ROOT/lazygit-config.yml"; then
    mv "$TMP_ROOT/lazygit-config.yml" "$LAZYGIT_CONFIG"
    echo "    merged Dracula theme into $LAZYGIT_CONFIG"
  else
    warn "yq merge failed; left $LAZYGIT_CONFIG unchanged"
  fi
fi

echo "==> Step 11: AXI ambient-context hooks"
# Each command is idempotent and repairs a stale binary path after a
# reinstall, so running it every time is a no-op once everything is in place.
for tool in "${AXI_AMBIENT_CONTEXT_TOOLS[@]}"; do
  if have_file "$VOLTA_HOME/bin/$tool"; then
    AXI_TOOL="$VOLTA_HOME/bin/$tool"
  else
    AXI_TOOL="$(command -v "$tool" || true)"
  fi
  if [ -n "$AXI_TOOL" ]; then
    echo "    $tool setup hooks"
    "$AXI_TOOL" setup hooks >/dev/null ||
      warn "\`$tool setup hooks\` failed; agents start without its ambient context"
  fi
done

echo "==> Step 12: Windows system defaults"
# The Windows half of system.defaults in configuration.nix. reg.exe writes the
# same value on every run, so this is idempotent by construction.
# windows-parity.md records the macOS defaults that have no equivalent here and
# the ones deliberately left alone.
reg_dword() {
  win reg.exe add "$1" /v "$2" /t REG_DWORD /d "$3" /f >/dev/null
}
reg_sz() {
  win reg.exe add "$1" /v "$2" /t REG_SZ /d "$3" /f >/dev/null
}

THEMES_KEY="HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"
EXPLORER_KEY="HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\Advanced"

reg_dword "$THEMES_KEY" AppsUseLightTheme 0   # NSGlobalDomain.AppleInterfaceStyle = Dark
reg_dword "$THEMES_KEY" SystemUsesLightTheme 0
reg_dword "$EXPLORER_KEY" HideFileExt 0       # AppleShowAllExtensions
reg_dword "$EXPLORER_KEY" HideIcons 1         # finder.CreateDesktop = false
reg_sz "HKCU\\Control Panel\\Keyboard" KeyboardDelay 0   # InitialKeyRepeat
reg_sz "HKCU\\Control Panel\\Keyboard" KeyboardSpeed 31  # KeyRepeat
# trackpad.Clicking = false. Harmless on a machine with no precision touchpad.
reg_dword "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\PrecisionTouchPad" TapsEnabled 0
echo "    applied; Explorer settings show up after a sign-out or an Explorer restart"

echo "==> Step 13: Windows OpenSSH client"
# home/.gitconfig.windows pins core.sshCommand to this exact binary, because it
# is the only ssh that can reach 1Password's named-pipe agent. It ships as an
# optional Windows feature, so a machine without it fails every git fetch and
# push with a bare "cannot run" error. Resolve it from SystemRoot rather than
# hardcoding C:, and install the inbox capability when it is missing -- not the
# winget OpenSSH package, which installs somewhere else entirely and would not
# satisfy the pinned path.
#
# This exists only for that pin, so a profile without 1Password skips it: its
# .gitconfig.work has no core.sshCommand and git uses its own bundled ssh.
SYSTEM_ROOT_DIR="$(cygpath -u "${SystemRoot:-${SYSTEMROOT:-C:\\Windows}}")"
OPENSSH_CLIENT="$SYSTEM_ROOT_DIR/System32/OpenSSH/ssh.exe"
if [ "$WITH_1PASSWORD" -eq 0 ]; then
  echo "    skipped (not part of the $PROFILE profile; only 1Password's agent needs it)"
elif [ -f "$OPENSSH_CLIENT" ]; then
  echo "    already installed ($OPENSSH_CLIENT)"
else
  echo "    not installed; enabling the OpenSSH Client capability (expect one UAC prompt)"
  OPENSSH_PS1="$TMP_ROOT/install-openssh-client.ps1"
  cat >"$OPENSSH_PS1" <<'PS1'
$name = 'OpenSSH.Client~~~~0.0.1.0'
$cap = Get-WindowsCapability -Online -Name $name -ErrorAction SilentlyContinue
if ($cap -and $cap.State -ne 'Installed') {
  Add-WindowsCapability -Online -Name $name | Out-Null
}
PS1
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command \
    "Start-Process -Verb RunAs -Wait -FilePath powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','$(cygpath -w "$OPENSSH_PS1")'" \
    >/dev/null 2>&1 || true

  if [ -f "$OPENSSH_CLIENT" ]; then
    echo "    installed"
  else
    warn "the Windows OpenSSH client is still missing from $OPENSSH_CLIENT; git over SSH will fail because .gitconfig.windows routes core.sshCommand through that exact path. From an elevated PowerShell run: Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0"
  fi
fi

echo "==> Step 14: commit signing"
# Signing is on for every profile (commit.gpgsign and gpg.format = ssh in the
# tracked .gitconfig); what differs is the signer program.
if [ "$WITH_1PASSWORD" -eq 1 ]; then
  # The signer's path embeds this machine's username, so it belongs in the
  # untracked ~/.gitconfig.local next to the signing key -- not in the tracked
  # .gitconfig.windows. `git config --file` edits that file surgically, so an
  # existing user.signingkey is left alone.
  OP_SSH_SIGN="$LOCALAPPDATA_DIR/1Password/app/8/op-ssh-sign.exe"
  if [ -f "$OP_SSH_SIGN" ]; then
    git config --file "$HOME/.gitconfig.local" gpg.ssh.program "$(cygpath -m "$OP_SSH_SIGN")"
    echo "    pointed gpg.ssh.program at $OP_SSH_SIGN"
  else
    warn "1Password's op-ssh-sign.exe is not installed yet; run this script again after signing in to 1Password so commit signing gets wired up"
  fi
else
  # No signer program is set, so git signs with its default ssh-keygen and the
  # key comes only from ~/.gitconfig.local. A machine that ran `personal` first
  # may still carry 1Password's signer there; that file is untracked and
  # per machine, so say so rather than edit it.
  echo "    no signer program set for the $PROFILE profile; git signs with ssh-keygen"
  if git config --file "$HOME/.gitconfig.local" --get gpg.ssh.program 2>/dev/null | grep -qi 1password; then
    warn "$HOME/.gitconfig.local still sets gpg.ssh.program to 1Password's signer, left over from the personal profile; commits will fail to sign. Remove it: git config --file \"$HOME/.gitconfig.local\" --unset gpg.ssh.program"
  fi
fi

if ! git config --file "$HOME/.gitconfig.local" --get user.signingkey >/dev/null 2>&1; then
  cat <<'EOF'

===================================================================
NEXT STEP: add this machine's git signing key to ~/.gitconfig.local

  [user]
      signingkey = ssh-ed25519 AAAA...
===================================================================
EOF
fi

# Not in the tracked .gitconfig (this repo is public), so a machine that predates
# this check, which got its address from there, needs it added. Warning only.
if ! git config --file "$HOME/.gitconfig.local" --get user.email >/dev/null 2>&1; then
  cat <<'EOF'

===================================================================
NEXT STEP: add this machine's git author email to ~/.gitconfig.local

  git config --file ~/.gitconfig.local user.email you@example.com
===================================================================
EOF
fi

echo
echo "==> Done. Re-run this script (or devtools-rebuild) to apply later changes."
echo "    Open a new WezTerm window to pick up the new shell configuration."

if [ ${#WARNINGS[@]} -gt 0 ]; then
  echo
  echo "==> ${#WARNINGS[@]} warning(s):"
  for w in "${WARNINGS[@]}"; do
    echo "    - $w"
  done
fi

cat <<'EOF'

==> Deliberately not installed here; see setup/windows-parity.md for why:
    herdr        beta on Windows, and its installer is an unpinned
                 `irm https://herdr.dev/install.ps1 | iex`. Run that by hand
                 if you want it.
    telepresence, weave gitops, tmux, ansible, mas, nix
EOF
