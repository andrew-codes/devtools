#!/usr/bin/env bash
# Exercise Step 6 with stand-in Volta shims, never the machine's npm.
# Extracted blocks use the variables and functions defined below.
# shellcheck disable=SC2016,SC2034,SC2329,SC1091
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/windows-npm.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
sed -n '/^if have_file "\$VOLTA_HOME\/bin\/npm".*then$/,/^echo "==> Step 7:/{ /^echo "==> Step 7:/d; p; }' "$root/setup/windows.sh" > "$tmp/step.sh"
mkdir -p "$tmp/home/.volta/bin" "$tmp/Program Files/Volta" "$tmp/tools"
cat > "$tmp/Program Files/Volta/npm" <<'SH'
#!/usr/bin/env bash
printf 'msi %s\n' "$*" >> "$LOG"
case "$*" in
  *twg-axi*) printf '#!/usr/bin/env bash\necho available\n' > "${0%/*}/twg-axi"; chmod +x "${0%/*}/twg-axi" ;;
esac
SH
cat > "$tmp/home/.volta/bin/npm" <<'SH'
#!/usr/bin/env bash
printf 'custom %s\n' "$*" >> "$LOG"
SH
chmod +x "$tmp/Program Files/Volta/npm" "$tmp/home/.volta/bin/npm"
run_step() (
  export VOLTA_HOME="$tmp/home/.volta" LOG="$tmp/log"
  export PATH="$VOLTA_HOME/bin:$tmp/Program Files/Volta:/usr/bin:/bin"
  GLOBAL_NPM_PACKAGES=('one@^1' '@andrew-codes/twg-axi@^0.2.2')
  have_file() { [ -f "$1" ] || [ -f "$1.exe" ] || [ -f "$1.cmd" ]; }
  warn() { echo "$*" >&2; }
  . "$tmp/step.sh"
)
run_step
[ "$(wc -l < "$tmp/log")" -eq 2 ]
grep -q '^custom install -g --ignore-scripts @andrew-codes/twg-axi@' "$tmp/log"
rm "$tmp/home/.volta/bin/npm" "$tmp/log"
run_step
[ -f "$tmp/log" ] && [ "$(wc -l < "$tmp/log")" -eq 2 ]
grep -q '^msi install -g --ignore-scripts @andrew-codes/twg-axi@' "$tmp/log"
[ "$(PATH="$tmp/Program Files/Volta:/usr/bin:/bin" bash -c 'twg-axi')" = available ]
sed -n '/^for tool in "${AXI_AMBIENT_CONTEXT_TOOLS\[@\]}"; do$/,/^done$/p' "$root/setup/windows.sh" > "$tmp/hooks.sh"
cat > "$tmp/Program Files/Volta/tasks-axi" <<'SH'
#!/usr/bin/env bash
printf '%s
' "$*" >> "$LOG"
SH
chmod +x "$tmp/Program Files/Volta/tasks-axi"
(
  export VOLTA_HOME="$tmp/home/.volta" LOG="$tmp/hooks-log"
  export PATH="$VOLTA_HOME/bin:$tmp/Program Files/Volta:/usr/bin:/bin"
  AXI_AMBIENT_CONTEXT_TOOLS=(tasks-axi)
  have_file() { [ -f "$1" ] || [ -f "$1.exe" ] || [ -f "$1.cmd" ]; }
  warn() { echo "$*" >&2; }
  . "$tmp/hooks.sh"
)
grep -qx 'setup hooks' "$tmp/hooks-log"
echo 'Windows npm shim cases passed' 
