#!/usr/bin/env bash
# Tests home/bin/k8s with stub `op` and `kubectl` first in PATH. The stub op
# emits a synthetic fake kubeconfig (never real data) in both forms: home-ops'
# escaped single line and real newlines. The stub kubectl checks that the
# --kubeconfig file descriptor holds multi-line YAML.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

cat > "$tmp/bin/op" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  whoami) exit 0 ;;
  read)
    doc=$'apiVersion: v1\nkind: Config\nclusters:\n- name: fake\n  cluster:\n    server: https://fake.invalid:6443\n'
    if [ "${FAKE_FORM:-}" = escaped ]; then
      printf '%s\n' "${doc//$'\n'/\\n}"
    else
      printf '%s' "$doc"
    fi ;;
esac
STUB
cat > "$tmp/bin/kubectl" <<'STUB'
#!/usr/bin/env bash
[ "$1" = --kubeconfig ] || { echo "no --kubeconfig" >&2; exit 1; }
cfg="$(cat "$2")"
[ "$(printf '%s\n' "$cfg" | wc -l)" -ge 6 ] || { echo "kubeconfig is not multi-line" >&2; exit 1; }
printf '%s\n' "$cfg" | grep -qx 'kind: Config' || { echo "missing 'kind: Config' line" >&2; exit 1; }
printf '%s\n' "$cfg" | grep -qx '    server: https://fake.invalid:6443' || { echo "missing indented server line" >&2; exit 1; }
if command -v ruby >/dev/null 2>&1; then
  printf '%s\n' "$cfg" | ruby -ryaml -e 'YAML.safe_load(STDIN.read)' || exit 1
fi
echo "stub kubectl ok: ${*:3}"
STUB
chmod +x "$tmp/bin/op" "$tmp/bin/kubectl"

fail=0
for form in escaped real; do
  if out="$(PATH="$tmp/bin:$PATH" FAKE_FORM="$form" bash "$root/home/bin/k8s" get pods 2>&1)" \
    && [ "$out" = "stub kubectl ok: get pods" ]; then
    echo "ok   - $form newlines"
  else
    echo "FAIL - $form newlines: $out"
    fail=1
  fi
done
exit "$fail"
