#!/usr/bin/env bash
#
# Makes ~/.gitconfig this machine's own file, which includes the shared settings.
#
#   setup/gitconfig.sh [--home DIR]
#
# `git config --global` writes to ~/.gitconfig, and so does every tool that sets
# git up: `gh auth login` adds a credential helper with the path of this
# machine's gh. A link into this repo would take those lines into the tracked
# file, where they break the other platforms and leave the checkout dirty. So
# the repo never supplies ~/.gitconfig itself, only what it includes:
#
#   ~/.gitconfig.shared  -> home/.gitconfig, which in turn includes
#   ~/.gitconfig.os      -> the OS-specific half
#   ~/.gitconfig.local   untracked, this machine's signing key and email
#
# The include goes in when it is missing. Everything else in the file is left
# alone, so a re-run keeps what tools wrote. git applies the file top to bottom:
# a value below the include wins over the shared one.
#
# Run by home.nix (ensureGitconfig) on macOS and Linux and by setup/windows.sh,
# after ~/.gitconfig.shared is linked. tests/gitconfig.test.sh covers it.

set -euo pipefail

home_dir="$HOME"
while [ $# -gt 0 ]; do
  case "$1" in
  --home) home_dir="${2:?--home needs a value}"; shift 2 ;;
  -h | --help) sed -n '3,23p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "Error: unknown argument '$1'." >&2; exit 2 ;;
  esac
done

gitconfig="$home_dir/.gitconfig"
tracked="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/home/.gitconfig"
# git expands the ~ itself, on every platform.
# shellcheck disable=SC2088
include="~/.gitconfig.shared"

if [ ! -e "$gitconfig" ] || [ "$gitconfig" -ef "$tracked" ]; then
  # Earlier versions of this repo linked ~/.gitconfig to the tracked file, and
  # git would write the include through that link. mv swaps the link for the new
  # file in one step, so a failure before it leaves git the config it had.
  printf '[include]\n\tpath = %s\n' "$include" >"$gitconfig.new"
  mv -f "$gitconfig.new" "$gitconfig"
elif ! git config --file "$gitconfig" --fixed-value --get-all include.path "$include" >/dev/null; then
  git config --file "$gitconfig" --add include.path "$include"
else
  exit 0
fi
echo "    ~/.gitconfig now includes the shared settings ($include)"
