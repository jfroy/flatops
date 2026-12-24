#!/usr/bin/env bash
# Run from any directory with yq (v4) and promtool on PATH.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app=kubernetes/apps/storage/maintenance/kantai1
sh -n "$app/collect.sh"
cat > "$tmp/log" <<'LOG'
Serial Number:    EXAMPLE
  9 Power_On_Hours          0x0032   079   079   000    Old_age   Always       -       65538
SMART Self-test log structure revision number 1
# 1  Extended offline    Self-test routine in progress  90%     2  -
# 2  Short offline       Aborted by host               90%     1  -
#10  Extended offline    Completed: read failure      20%     65534   123
#11  Short offline       Completed without error      00%     65533   -
LOG
# Keep the latest terminal outcome of each type across a 16-bit lifetime wrap.
check() {
    actual=$(awk -f "$app/selftest.awk" "$1" | awk '{print $NF}' | paste -sd ' ' -)
    if [[ "$actual" != "$2" ]]; then
        echo "Expected $2, got $actual" >&2
        exit 1
    fi
}
check "$tmp/log" "1 3600 2 14400"
head -3 "$tmp/log" > "$tmp/empty"
check "$tmp/empty" "3 -1 3 -1"
sed 's/Aborted by host/Completed without error/;s/Completed: read failure/Interrupted (host reset)/' "$tmp/log" > "$tmp/retry"
check "$tmp/retry" "0 3600 1 14400"
if awk -f "$app/selftest.awk" /dev/null; then
    echo "Accepted an unreadable log" >&2
    exit 1
fi
yq '.spec' kubernetes/apps/observability-agents/smartctl-exporter/app/prometheusrule.yaml > "$tmp/rules.yml"
cp scripts/tests/smart-selftests.yaml "$tmp/tests.yml"
cd "$tmp"
promtool check rules rules.yml
promtool test rules tests.yml
