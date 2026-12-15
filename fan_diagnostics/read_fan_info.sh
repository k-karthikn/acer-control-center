#!/usr/bin/bash
set -euo pipefail

(( $# == 0 )) || { printf 'Usage: read_fan_info.sh\n' >&2; exit 2; }
if (( EUID != 0 )); then
    exec /usr/bin/pkexec /usr/bin/bash "$(realpath -- "$0")"
fi

exec 9>/run/lock/acer-kbd-control.lock
/usr/bin/flock -x 9
[[ -e /proc/acpi/call ]] || /usr/bin/modprobe acpi_call

fan=0
for command in 0x63 0x64 0x6E; do
    fan=$((fan + 1))
    printf '\\_SB_.WMI_.WMBB 0 %s 0\n' "$command" > /proc/acpi/call
    response=$(/usr/bin/tr -d '\000' < /proc/acpi/call)
    [[ $response =~ ^0x[0-9a-fA-F]+$ ]] || {
        printf '%s: unexpected response: %s\n' "$command" "$response" >&2
        exit 1
    }
    value=$((response))
    high=$(((value >> 16) & 255))
    middle=$(((value >> 8) & 255))
    low=$((value & 255))
    temperature=$((high >= 128 ? high - 256 : high))
    if (( temperature <= 1 )); then
        printf 'Fan %d: unavailable (command %s, raw %s, bytes %02X %02X %02X)\n' \
            "$fan" "$command" "$response" "$high" "$middle" "$low"
    else
        percent=$(((low * 100 + 127) / 255))
        printf 'Fan %d: reported level %d%%, temperature %d°C (command %s, raw %s, bytes %02X %02X %02X)\n' \
            "$fan" "$percent" "$temperature" "$command" "$response" "$high" "$middle" "$low"
    fi
done

printf 'The reported level is not a measured RPM. No fan setting was changed.\n'
