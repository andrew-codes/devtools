#!/usr/bin/env bash
# Signing in to GitHub with gh on Linux must leave the devtools checkout clean,
# because provisioning only pulls a clean one. Builds the git config links and
# the ensureGitconfig step out of home.nix, puts them in a scratch home with its
# own clone of this repo, and lets the real gh write its credential helper. The
# sign-in is a stand-in hosts.yml; nothing here reaches the network or the real
# home. Needs nix and gh, on x86_64 Linux.
set -euo pipefail

if [ "$(uname -s)/$(uname -m)" != Linux/x86_64 ]; then
  echo "skip - home.nix's Linux configuration only builds on x86_64 Linux"
  exit 0
fi

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
home="$tmp/home"
checkout="$tmp/devtools"
mkdir -p "$home/.config/gh"
git clone -q "$root" "$checkout"
ln -s "$checkout" "$home/.dotfiles"
printf 'github.com:\n  user: someone\n  oauth_token: stand-in\n  git_protocol: https\n' > "$home/.config/gh/hosts.yml"
printf '[user]\n\temail = someone@example.com\n' > "$home/.gitconfig.local"

# $1 the nix subcommand, $2 the attribute of the home-manager config.
from_home_nix() {
  local command="$1" attribute="$2"
  shift 2
  DEVTOOLS_USER=someone DEVTOOLS_HOME="$home" nix --extra-experimental-features "nix-command flakes" \
    "$command" --impure --no-warn-dirty "$root#homeConfigurations.linux-personal.$attribute" "$@"
}
# Only the scratch home's own config: no system file, and nothing a caller set
# through GIT_* or GH_* variables.
in_home() {
  env -i PATH="$PATH" HOME="$home" GIT_CONFIG_NOSYSTEM=1 "$@"
}

links="$(from_home_nix eval config.home.file --raw --apply \
  'f: builtins.concatStringsSep "\n" (builtins.filter (n: builtins.match "\\.gitconfig.*" n != null) (builtins.attrNames f))')"
for link in $links; do
  ln -s "$(from_home_nix build "config.home.file.\"$link\".source" --no-link --print-out-paths)" "$home/$link"
done
from_home_nix eval config.home.activation --raw --apply 'a: a.ensureGitconfig.data or ""' > "$tmp/ensure.sh"
from_home_nix build pkgs.git --no-link
from_home_nix build pkgs.coreutils --no-link
activate() { in_home DRY_RUN_CMD= bash -eu -o pipefail "$tmp/ensure.sh"; }

fail=0
check() {
  if [ "$2" = "$3" ]; then
    echo "ok   - $1"
  else
    printf 'FAIL - %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    fail=1
  fi
}

activate
in_home gh auth setup-git
check "gh's sign-in leaves the checkout clean" "" "$(git -C "$checkout" status --porcelain)"

activate
helper="$(in_home git config --get-urlmatch credential.helper https://github.com || true)"
check "git asks gh for the GitHub credential, also after a rebuild" "auth git-credential" "${helper#* }"
check "git still reads the tracked settings" "nvim" "$(in_home git config core.editor || true)"
check "git still reads ~/.gitconfig.local" "someone@example.com" "$(in_home git config user.email || true)"
exit "$fail"
