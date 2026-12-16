#!/usr/bin/env bash
# ~/.gitconfig is never part of this repo, on any platform: what tools write to
# it names paths of one machine. So no configuration may link it, and signing in
# to GitHub with gh must leave the checkout clean (provisioning only pulls a
# clean one) while git still reads the tracked settings.
#
# Runs on macOS and Linux, in a scratch home with its own clone of this repo. It
# starts from the layout of earlier versions, with ~/.gitconfig linked to the
# tracked file, and lets the real gh write its credential helper. On x86_64
# Linux the links and the setup step are built out of home.nix; elsewhere the
# test makes the same links and runs setup/gitconfig.sh itself. The sign-in is a
# stand-in hosts.yml; nothing here needs a GitHub account or touches the real
# home. Needs nix and gh. The clone holds HEAD: commit setup/gitconfig.sh first.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$tmp/home"
checkout="$tmp/devtools"
mkdir -p "$home/.config/gh"
git clone -q "$root" "$checkout"
ln -s "$checkout" "$home/.dotfiles"
ln -s "$home/.dotfiles/home/.gitconfig" "$home/.gitconfig"
printf 'github.com:\n  user: someone\n  oauth_token: stand-in\n  git_protocol: https\n' > "$home/.config/gh/hosts.yml"
printf '[user]\n\temail = someone@example.com\n' > "$home/.gitconfig.local"

fail=0
check() {
  if [ "$2" = "$3" ]; then
    echo "ok   - $1"
  else
    printf 'FAIL - %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    fail=1
  fi
}

# $1 the nix subcommand, $2 the flake attribute.
from_flake() {
  local command="$1" attribute="$2"
  shift 2
  DEVTOOLS_USER=someone DEVTOOLS_HOME="$home" nix --extra-experimental-features "nix-command flakes" \
    "$command" --impure --no-warn-dirty "$root#$attribute" "$@"
}
gitconfig_links() {
  from_flake eval "$1" --raw --apply \
    'f: builtins.concatStringsSep " " (builtins.filter (n: builtins.match "\\.gitconfig.*" n != null) (builtins.attrNames f))'
}
# Only the scratch home's own config: no system file, and nothing a caller set
# through GIT_* or GH_* variables.
in_home() {
  env -i PATH="$PATH" HOME="$home" GIT_CONFIG_NOSYSTEM=1 "$@"
}

user="$(sed -n 's/^ *user = "\(.*\)";$/\1/p' "$root/flake.nix")"
for config in \
  "darwinConfigurations.mac.config.home-manager.users.$user" \
  "darwinConfigurations.mac-personal.config.home-manager.users.$user" \
  "darwinConfigurations.mac-work.config.home-manager.users.$user" \
  homeConfigurations.linux-personal.config \
  homeConfigurations.linux-work.config; do
  check "$(cut -d. -f2 <<<"$config") does not link ~/.gitconfig" \
    ".gitconfig.os .gitconfig.shared" "$(gitconfig_links "$config.home.file")"
done

if [ "$(uname -s)/$(uname -m)" = Linux/x86_64 ]; then
  linux=homeConfigurations.linux-personal
  for link in $(gitconfig_links "$linux.config.home.file"); do
    ln -sfn "$(from_flake build "$linux.config.home.file.\"$link\".source" --no-link --print-out-paths)" "$home/$link"
  done
  from_flake eval "$linux.config.home.activation" --raw --apply 'a: a.ensureGitconfig.data or ""' > "$tmp/ensure.sh"
  for package in git coreutils bash; do from_flake build "$linux.pkgs.$package" --no-link; done
  activate() { in_home DRY_RUN_CMD= bash -eu -o pipefail "$tmp/ensure.sh"; }
else
  ln -s "$home/.dotfiles/home/.gitconfig" "$home/.gitconfig.shared"
  ln -s "$home/.dotfiles/home/.gitconfig.macos" "$home/.gitconfig.os"
  activate() { in_home bash "$checkout/setup/gitconfig.sh" --home "$home"; }
fi

activate || fail=1
in_home gh auth setup-git || fail=1
check "gh's sign-in leaves the checkout clean" "" "$(git -C "$checkout" status --porcelain)"

activate || fail=1
helper="$(in_home git config --get-urlmatch credential.helper https://github.com || true)"
check "git asks gh for the GitHub credential, also after a rebuild" "auth git-credential" "${helper#* }"
check "git still reads the tracked settings" "main" "$(in_home git config init.defaultBranch || true)"
check "git still reads ~/.gitconfig.local" "someone@example.com" "$(in_home git config user.email || true)"
exit "$fail"
