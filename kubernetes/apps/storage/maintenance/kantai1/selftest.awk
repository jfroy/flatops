# smartctl 7.5 ATA log, newest first. Keep each type independent of the other.
# Result: 0 passed, 1 aborted/interrupted, 2 failed, 3 no finished test in log.
/^Serial Number:/ { serial = $3 }
$1 == 9 && $2 == "Power_On_Hours" { hours = $10 }
/^SMART Self-test log structure revision/ { log_seen = 1 }
/^#[ ]*[0-9]+ +(Short|Extended) / {
    kind = ($0 ~ / Short /) ? "short" : "extended"
    if (kind in result || /in progress/) next
    # The log index may be "# 1" or "#10". The lifetime follows the percentage.
    if (!match($0, /[0-9]+% +[0-9]+/)) { invalid = 1; next }
    split(substr($0, RSTART, RLENGTH), parts, /% +/)
    # ATA self-test lifetime is a 16-bit power-on hour counter.
    age[kind] = (hours - parts[2] + 65536) % 65536
    if (/Completed without error/) result[kind] = 0
    else if (/Aborted by host|Interrupted/) result[kind] = 1
    else result[kind] = 2
}
function emit(kind, labels) {
    labels = "{instance=\"kantai1\",serial_number=\"" serial "\",test_type=\"" kind "\"}"
    print "smart_selftest_result" labels, (kind in result ? result[kind] : 3)
    print "smart_selftest_age_seconds" labels, (kind in age ? age[kind] * 3600 : -1)
}
END {
    if (invalid || !log_seen || serial !~ /^[A-Za-z0-9_.-]+$/ || hours !~ /^[0-9]+$/) exit 1
    emit("short")
    emit("extended")
}
