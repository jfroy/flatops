#!/bin/sh
# Read the ATA logs only. The existing maintenance jobs start the tests.
set -eu
export LC_ALL=C
failed=0
collected=0
cat > /tmp/metrics <<'METRICS'
# HELP smart_selftest_result Latest finished attempt (0 passed, 1 interrupted, 2 failed, 3 no history).
# TYPE smart_selftest_result gauge
# HELP smart_selftest_age_seconds Powered-on seconds since that attempt, or -1 if none was logged.
# TYPE smart_selftest_age_seconds gauge
METRICS
for disk in /dev/sd?; do
    [ -b "$disk" ] || continue
    rc=0
    timeout 20 smartctl -i -A -l selftest "$disk" > /tmp/report || rc=$?
    # Bits 3-7 report disk health/history, including the failures we need to export.
    if [ $((rc & 7)) -ne 0 ] || ! awk -f /scripts/selftest.awk /tmp/report >> /tmp/metrics; then
        echo "Cannot read SMART self-test history for $disk (smartctl exit $rc)" >&2
        failed=1
    else
        collected=1
    fi
done
# Publish healthy disks even if another disk has disappeared.
test "$collected" = 1
wget -T 30 -O /dev/null --post-file /tmp/metrics \
    http://vmagent-kantai.observability.svc:8429/api/v1/import/prometheus
exit "$failed"
