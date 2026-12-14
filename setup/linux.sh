#!/usr/bin/env bash
#
# First-time bootstrap and re-runnable rebuild for Linux (Ubuntu 24.04, x86_64).
#
# Peer of setup/macOS.sh and setup/windows.sh. The Nix half is the same as on
# macOS: Determinate Nix, then the flake's profile output. Linux has no
# nix-darwin, so the profile is applied with standalone home-manager
# (`homeConfigurations.linux-<profile>`, from the same home.nix). What Nix does
# not do here, this script does: the three tools that come from apt, one release
# binary, and the login shell.
#
# setup/windows-parity.md maps every macOS entry to what this script (and
# home.nix) does -- or deliberately does not do -- about it on Linux. Keep it in
# step with this file.
#
# Re-running is the supported way to apply changes: every step is a no-op once
# it has been done, and this file is symlinked onto PATH as `devtools-rebuild`,
# the same name macOS (rebuild.sh) and Windows (setup/windows.sh) use. There is
# no separate Linux rebuild command, because there is nothing a rebuild would do
# that a re-run does not.
#
# Run it as the login user, never as root: the user and home directory it
# configures are the ones it runs as. The only sudo it uses is for Nix's own
# installer, apt and chsh.

set -euo pipefail

# The repo root, one level up from this script's own directory. Resolved through
# the symlink first, as setup/windows.sh does: the supported way to re-run this
# is ~/.local/bin/devtools-rebuild, which is a link to this file, and a plain
# dirname would land in ~/.local.
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"

# Cheap guard, because getting this wrong is silent: step 2 would repoint
# ~/.dotfiles at the wrong directory and every config link would dangle.
if [ ! -f "$SCRIPT_DIR/setup/linux.sh" ]; then
  echo "Error: could not locate the repo root (resolved $SCRIPT_DIR)." >&2
  exit 1
fi

if [ "$(uname -s)" != Linux ] || [ "$(uname -m)" != x86_64 ]; then
  echo "Error: setup/linux.sh is for Linux on x86_64, not $(uname -s) / $(uname -m)." >&2
  exit 1
fi
if [ "$(id -u)" -eq 0 ]; then
  echo "Error: run this as the login user, not root; it configures the account it runs as." >&2
  exit 1
fi

# The account being configured, taken from the machine and never from this repo.
# flake.nix reads these two from the environment (DEVTOOLS_USER, DEVTOOLS_HOME),
# so a machine whose login user is not `andrew` needs no edit. HOME is taken from
# the account database rather than trusted, because `sudo -u <user>` without -H
# leaves the caller's.
REAL_USER="$(id -un)"
REAL_HOME="$(getent passwd "$REAL_USER" | cut -d: -f6)"
if [ -z "$REAL_HOME" ] || [ ! -d "$REAL_HOME" ]; then
  echo "Error: could not find a home directory for $REAL_USER." >&2
  exit 1
fi
export HOME="$REAL_HOME"

# Which profile this machine uses: --profile, else the recorded one, else
# personal. setup/profile.sh owns the rules and the validation, and records the
# choice when --profile is given. A rejected value stops the run here.
PROFILE="$("$SCRIPT_DIR/setup/profile.sh" "$@")"
echo "==> Profile: $PROFILE (user $REAL_USER, home $REAL_HOME)"

# ---------------------------------------------------------------------------
# Pins for what Nix does not provide. Each is verified against the vendor's own
# page; setup/windows-parity.md records where.
# ---------------------------------------------------------------------------

# herdr has no nixpkgs package. Pinned to the release Homebrew ships on macOS;
# the binary is checked against the SHA-256 GitHub publishes for that asset.
# herdr updates itself (`herdr update`), so an installed version at or above this
# one is left alone rather than downgraded. Bump with the Homebrew formula.
HERDR_VERSION="0.9.5" # https://github.com/herdrdev/herdr/releases
HERDR_SHA256="14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d" # herdr-linux-x86_64

# Signing keys of the apt repositories, by primary-key fingerprint. The key is
# downloaded over TLS and only used when it is this one.
# Docker's is the key as served on 2026-12-14: its install page publishes no
# fingerprint to check it against.
DOCKER_KEY_FPR="9DC858229FC7DD38854AE2D88D81803C0EBFCD88"     # https://download.docker.com/linux/ubuntu/gpg

# Problems that must not stop the run (a network blip, no sudo) are collected
# and listed at the end, the way setup/windows.sh does.
WARNINGS=()
warn() {
  WARNINGS+=("$1")
  echo "    WARNING: $1" >&2
}

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

echo "==> Step 1: Determinate Nix"
# A shell that has not read the profile scripts (Ansible, a non-login ssh
# command) can have Nix installed and still not see it; look in its own place
# before deciding it is missing.
NIX_PROFILE_SCRIPT=/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
if ! command -v nix >/dev/null 2>&1 && [ -r "$NIX_PROFILE_SCRIPT" ]; then
  # shellcheck disable=SC1090
  . "$NIX_PROFILE_SCRIPT"
fi
if command -v nix >/dev/null 2>&1; then
  echo "    nix already installed, skipping"
else
  for tool in curl git sudo; do
    command -v "$tool" >/dev/null 2>&1 || {
      echo "Error: $tool is needed before Nix can be installed (sudo apt-get install $tool)." >&2
      exit 1
    }
  done
  curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix |
    sh -s -- install --no-confirm
  # shellcheck disable=SC1090
  . "$NIX_PROFILE_SCRIPT"
fi
command -v git >/dev/null 2>&1 || {
  echo "Error: git is needed (Nix reads this repo through it). sudo apt-get install git" >&2
  exit 1
}

echo "==> Step 2: symlink this repo to ~/.dotfiles"
# home.nix resolves its mkOutOfStoreSymlink paths through ~/.dotfiles, so this
# has to exist before the first switch or the links will dangle.
ln -sfn "$SCRIPT_DIR" "$HOME/.dotfiles"

echo "==> Step 3: apt packages (Google Chrome, Docker Engine, zsh)"
# These come from apt, not Nix, on purpose:
#   - Chrome: chrome-devtools-axi launches the installed stable channel and has
#     nothing to fall back on. nixpkgs' google-chrome is an unfree repackaging
#     that trails the stable channel and sits in the Nix store, away from the
#     system's own libraries, AppArmor profile and updater.
#   - Docker: the engine is a root daemon with a system service and a group; it
#     belongs to the OS package manager, from Docker's own signed repository.
#   - zsh: the login shell. A path under /usr/bin cannot go missing when a
#     home-manager generation is rolled back, which a login shell must not.
# Needs root. Not fatal when it is unavailable: the rest of setup does not need
# these, and the warning says how to finish.
APT_OK=1
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
fi
if [ "${ID:-}" != ubuntu ]; then
  APT_OK=0
  warn "this is not Ubuntu (${ID:-unknown}), so the apt steps (Chrome, Docker, zsh) were skipped"
elif sudo -n true 2>/dev/null; then
  :
elif [ -t 0 ] && sudo -v; then
  :
else
  APT_OK=0
  warn "sudo needs a password and there is no terminal, so the apt steps (Chrome, Docker, zsh) were skipped; re-run from a terminal"
fi

# --force-confold keeps a configuration file that already exists when a package
# ships its own. It matters for zsh: Nix's installer writes /etc/zsh/zshrc before
# this step, and without a stated answer dpkg stops at its prompt and leaves
# every later install broken.
apt_get() {
  sudo env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold -y "$@"
}

# Print the primary key's fingerprint of an armored key file.
key_fingerprint() {
  GNUPGHOME="$(mktemp -d "$TMP_ROOT/gnupg.XXXXXX")" gpg --show-keys --with-colons "$1" |
    awk -F: '$1 == "fpr" { print $10; exit }'
}

# Install a repository's signing key at /etc/apt/keyrings/<name>.asc, but only if
# it is the expected one. $1 name, $2 url, $3 fingerprint.
install_apt_key() {
  local name="$1" url="$2" want="$3" file have
  file="$TMP_ROOT/$name.asc"
  curl -fsSL --retry 3 --retry-all-errors -o "$file" "$url" || return 1
  have="$(key_fingerprint "$file")"
  if [ "$have" != "$want" ]; then
    echo "    $name: the signing key at $url is $have, not $want; not trusting it" >&2
    return 1
  fi
  sudo install -d -m 0755 /etc/apt/keyrings || return 1
  sudo install -m 0644 "$file" "/etc/apt/keyrings/$name.asc"
}

# Write a deb822 source file only when its content changed, so a re-run touches
# nothing. $1 path, content on stdin.
write_apt_source() {
  local path="$1" new
  new="$(mktemp "$TMP_ROOT/source.XXXXXX")"
  cat >"$new"
  if sudo test -f "$path" && sudo cmp -s "$new" "$path"; then
    return 0
  fi
  sudo install -m 0644 "$new" "$path"
}

install_chrome() {
  if dpkg -s google-chrome-stable >/dev/null 2>&1; then
    echo "    google-chrome-stable (installed)"
    return 0
  fi
  # Google's documented install: the .deb, whose own postinst adds Google's apt
  # repository and signing key, so later updates arrive through apt.
  local deb="$TMP_ROOT/google-chrome-stable_current_amd64.deb"
  echo "    google-chrome-stable: downloading"
  curl -fsSL --retry 3 --retry-all-errors -o "$deb" \
    https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb || return 1
  apt_get install "$deb"
}

install_docker() {
  # The engine's group is the privilege: members get a root-equivalent socket.
  # Same trust as the passwordless sudo this account already has.
  if dpkg -s docker-ce >/dev/null 2>&1; then
    echo "    docker-ce (installed)"
  else
    install_apt_key docker https://download.docker.com/linux/ubuntu/gpg "$DOCKER_KEY_FPR" || return 1
    write_apt_source /etc/apt/sources.list.d/docker.sources <<EOF || return 1
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
    apt_get update || return 1
    apt_get install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || return 1
  fi
  if ! getent group docker | cut -d: -f4 | tr ',' '\n' | grep -qx "$REAL_USER"; then
    sudo usermod -aG docker "$REAL_USER" || return 1
    echo "    added $REAL_USER to the docker group (takes effect at the next login)"
  fi
}

if [ "$APT_OK" -eq 1 ]; then
  # gnupg checks the repository keys; ca-certificates and curl are what every
  # download here uses; libatomic1 is a runtime dependency of the Node binaries
  # Volta downloads, and a minimal Ubuntu image lacks it. Most are normally
  # already there.
  MISSING=()
  for pkg in ca-certificates curl gnupg libatomic1 zsh; do
    dpkg -s "$pkg" >/dev/null 2>&1 || MISSING+=("$pkg")
  done
  if [ ${#MISSING[@]} -gt 0 ]; then
    echo "    apt: installing ${MISSING[*]}"
    if ! { apt_get update && apt_get install "${MISSING[@]}"; }; then
      warn "apt could not install ${MISSING[*]}; the apt steps below may fail"
    fi
  fi
  install_chrome || warn "Google Chrome did not install; chrome-devtools-axi has no browser until it does. See the apt error above."
  install_docker || warn "Docker Engine did not install. See the error above."
fi

echo "==> Step 4: apply the $PROFILE profile (standalone home-manager)"
# `--impure` is what lets flake.nix read DEVTOOLS_USER and DEVTOOLS_HOME; every
# other input stays pinned by flake.lock, and home-manager itself is the locked
# one (the flake's own `packages.x86_64-linux.home-manager`), not whatever the
# release branch holds today. `-b bak` moves a file home-manager would
# overwrite aside as <name>.bak instead of aborting, as the macOS module does.
NIX_FLAGS=(--extra-experimental-features "nix-command flakes")
DEVTOOLS_USER="$REAL_USER" DEVTOOLS_HOME="$REAL_HOME" \
  nix "${NIX_FLAGS[@]}" run "$HOME/.dotfiles#home-manager" -- \
  switch --flake "$HOME/.dotfiles#linux-$PROFILE" --impure -b bak

# What the switch installed is on PATH for later steps and for this script's own
# children; a new login shell gets the same from home.sessionPath.
PATH="$HOME/.nix-profile/bin:$HOME/.local/bin:$HOME/go/bin:$HOME/.volta/bin:$PATH"
export PATH

echo "==> Step 5: herdr, Claude Code and Codex"
# Not in nixpkgs. A pinned, checksum-verified release binary into ~/.local/bin,
# which is already on PATH; the herdr config is linked by home.nix.
install_herdr() {
  local dest="$HOME/.local/bin/herdr" have bin
  if [ -x "$dest" ]; then
    have="$("$dest" --version 2>/dev/null | awk '{ print $2; exit }')"
    if [ -n "$have" ] &&
      [ "$(printf '%s\n%s\n' "$HERDR_VERSION" "$have" | sort -V | head -n1)" = "$HERDR_VERSION" ]; then
      echo "    herdr $have (installed)"
      return 0
    fi
  fi
  bin="$TMP_ROOT/herdr"
  echo "    herdr $HERDR_VERSION: downloading"
  curl -fsSL --retry 3 --retry-all-errors -o "$bin" \
    "https://github.com/herdrdev/herdr/releases/download/v$HERDR_VERSION/herdr-linux-x86_64" || return 1
  if [ "$(sha256sum "$bin" | cut -d' ' -f1)" != "$HERDR_SHA256" ]; then
    echo "    herdr: checksum mismatch; not installed" >&2
    return 1
  fi
  chmod +x "$bin"
  mkdir -p "$HOME/.local/bin"
  # One rename, so an interrupted run never leaves a half-written binary.
  cp "$bin" "$dest.new" && mv -f "$dest.new" "$dest"
}
install_herdr || warn "herdr did not install"

# Claude Code: Anthropic's native installer, the route its setup docs recommend
# for Linux and the only one that updates itself (the apt, Homebrew and WinGet
# builds do not). It needs no root, writes under ~/.local and ~/.claude, and
# verifies the binary against Anthropic's published checksum. Not nixpkgs'
# `claude-code`: a frozen copy of an agent that releases weekly. Installed once
# and then left to update itself, so a re-run does nothing; `claude update`
# forces it. The `latest` channel, the one macOS takes from claude-code@latest.
install_claude_code() {
  local script="$TMP_ROOT/claude-install.sh"
  if [ -x "$HOME/.local/bin/claude" ]; then
    echo "    claude $("$HOME/.local/bin/claude" --version 2>/dev/null | awk '{ print $1; exit }') (installed; it updates itself)"
    return 0
  fi
  echo "    claude: downloading Anthropic's installer"
  curl -fsSL --retry 3 --retry-all-errors -o "$script" https://claude.ai/install.sh || return 1
  bash "$script" latest
}
install_claude_code || warn "Claude Code did not install. See the error above; re-run this script to retry."

# Codex CLI (personal profile): OpenAI's standalone installer, the route its
# install docs list first for Linux and the one that needs no Node. It verifies
# the download against the release's SHA-256 manifest and puts the binary in
# ~/.local/bin, which is on PATH by now, so it does not touch a shell profile.
# Not nixpkgs' `codex` (0.146.0 at lock time against 0.177 upstream), and not
# the npm package, which would mean adding it to home.nix's shared npm list and
# so to macOS. The docs' update command is this same installer, so a re-run of
# this script leaves an installed codex alone; run
# `curl -fsSL https://chatgpt.com/codex/install.sh | sh` to update it.
install_codex() {
  local script="$TMP_ROOT/codex-install.sh"
  if [ -x "$HOME/.local/bin/codex" ]; then
    echo "    codex $("$HOME/.local/bin/codex" --version 2>/dev/null | awk '{ print $2; exit }') (installed)"
    return 0
  fi
  echo "    codex: downloading OpenAI's installer"
  curl -fsSL --retry 3 --retry-all-errors -o "$script" https://chatgpt.com/codex/install.sh || return 1
  sh "$script"
}
if [ "$PROFILE" = personal ]; then
  install_codex || warn "Codex CLI did not install. See the error above; re-run this script to retry."
fi

echo "==> Step 6: login shell"
# macOS gets zsh as the login shell from nix-darwin; home-manager only writes
# ~/.zshrc and never touches the account. Everything in home.nix's shell block
# (the aliases, oh-my-zsh, the ~/.env loader) is zsh, so without this an SSH
# login lands in bash with none of it.
ZSH_BIN=/usr/bin/zsh
CURRENT_SHELL="$(getent passwd "$REAL_USER" | cut -d: -f7)"
if [ "$CURRENT_SHELL" = "$ZSH_BIN" ]; then
  echo "    $REAL_USER already uses $ZSH_BIN"
elif [ "$APT_OK" -ne 1 ] || [ ! -x "$ZSH_BIN" ]; then
  warn "the login shell is still $CURRENT_SHELL because zsh is not installed; after installing it run: sudo chsh -s $ZSH_BIN $REAL_USER"
else
  grep -qxF "$ZSH_BIN" /etc/shells || echo "$ZSH_BIN" | sudo tee -a /etc/shells >/dev/null
  # Through sudo so it does not ask for the account password.
  if sudo chsh -s "$ZSH_BIN" "$REAL_USER"; then
    echo "    login shell is now $ZSH_BIN (takes effect at the next login)"
  else
    warn "could not change the login shell; run: sudo chsh -s $ZSH_BIN $REAL_USER"
  fi
fi

echo "==> Step 7: commit signing"
# Signing is on for both profiles (commit.gpgsign and gpg.format = ssh in the
# tracked .gitconfig). Linux has no 1Password desktop app to supply a signer, so
# there is no signer program to write here: git signs with ssh-keygen through
# the agent the SSH client forwards (home/.gitconfig.linux), and the key comes
# only from the untracked ~/.gitconfig.local.
if ! git config --file "$HOME/.gitconfig.local" --get user.signingkey >/dev/null 2>&1; then
  cat <<'EOF'

===================================================================
NEXT STEP: add this machine's git signing key to ~/.gitconfig.local

  [user]
      signingkey = ssh-ed25519 AAAA...

This is the PUBLIC key of a key in the SSH agent you forward to this
machine (`ssh-add -L` lists them). The private key never lives here;
commits sign through the forwarded agent, so sign from an SSH session
that forwards one.
===================================================================
EOF
fi

# Not in the tracked .gitconfig (this repo is public). Warning only.
if ! git config --file "$HOME/.gitconfig.local" --get user.email >/dev/null 2>&1; then
  cat <<'EOF'

===================================================================
NEXT STEP: add this machine's git author email to ~/.gitconfig.local

  git config --file ~/.gitconfig.local user.email you@example.com
===================================================================
EOF
fi

# Fail the run when a tool this script exists to provide is not on PATH, so a
# caller such as home-ops sees a non-zero exit instead of a quiet gap. The rest of
# the output still prints first. Chrome and Docker are only expected where the
# apt steps ran.
echo "==> Step 8: check what was installed"
REQUIRED=(claude herdr tmux node nvim twg treehouse no-mistakes)
if [ "$PROFILE" = personal ]; then
  REQUIRED+=(codex)
fi
if [ "$APT_OK" -eq 1 ]; then
  REQUIRED+=(google-chrome-stable docker zsh)
fi
MISSING_TOOLS=()
for tool in "${REQUIRED[@]}"; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "    $tool: $(command -v "$tool")"
  else
    echo "    $tool: MISSING" >&2
    MISSING_TOOLS+=("$tool")
  fi
done
if [ ${#MISSING_TOOLS[@]} -gt 0 ]; then
  warn "not on PATH after setup: ${MISSING_TOOLS[*]}"
fi

echo
echo "==> Done. Re-run this script (or devtools-rebuild) to apply later changes."
echo "    Log out and back in to pick up the new login shell and the docker group."

if [ ${#WARNINGS[@]} -gt 0 ]; then
  echo
  echo "==> ${#WARNINGS[@]} warning(s):"
  for w in "${WARNINGS[@]}"; do
    echo "    - $w"
  done
fi

# Secrets are never filled in here; the home-manager switch stubbed each key in
# ~/.env with no value. Say which are still empty, as the shells themselves do.
if [ -f "$HOME/.env" ]; then
  UNSET_SECRETS="$(grep -E '^[A-Za-z_][A-Za-z0-9_]*=$' "$HOME/.env" | sed 's/=$//' | paste -sd ' ' -)"
  if [ -n "$UNSET_SECRETS" ]; then
    cat <<EOF

===================================================================
NEXT STEP: set these secrets in ~/.env (left empty on purpose):

  $UNSET_SECRETS
===================================================================
EOF
  fi
fi

cat <<'EOF'

===================================================================
NEXT STEP: sign in to Atlassian once, by hand (a browser OAuth flow
that setup never runs):

  twg login
===================================================================

==> Deliberately not installed here; see setup/windows-parity.md for why:
    wezterm, zed, lens, 1password (the desktop app), docker desktop,
    raycast, dia, logi options+, claude desktop, chatgpt,
    terminal-notifier, infinitary (installed by home-ops)
EOF

# The warning list above already said what is missing; the exit status says it again.
[ ${#MISSING_TOOLS[@]} -eq 0 ] || exit 1
