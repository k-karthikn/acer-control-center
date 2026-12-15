#!/usr/bin/bash
set -euo pipefail

# Five-second fan-control probe. --dry-run is the default and changes nothing.
# --run requires Polkit and schedules an independent return-to-auto command.

case "${1:---dry-run}" in
    --dry-run)
        (( $# <= 1 )) || exit 2
        printf 'Would read fan 1 (WMI getter 0x63).\n'
        printf 'Would schedule automatic fan mode (WMI 0x69, argument 0x0F) after 20 seconds.\n'
        printf 'Would set all four fan slots to the maximum value for 5 seconds (WMI 0x68, argument 0xFFFFFFFF).\n'
        printf 'Would read fan 1 again and restore automatic fan mode immediately.\n'
        exit 0
        ;;
    --run)
        (( $# == 1 )) || exit 2
        ;;
    *)
        printf 'Usage: test_fan_control.sh [--dry-run|--run]\n' >&2
        exit 2
        ;;
esac

if (( EUID != 0 )); then
    exec /usr/bin/pkexec /usr/bin/bash "$(realpath -- "$0")" --run
fi

command -v systemd-run >/dev/null || { printf 'systemd-run is required\n' >&2; exit 1; }
exec 9>/run/lock/acer-kbd-control.lock
/usr/bin/flock -x 9
[[ -e /proc/acpi/call ]] || /usr/bin/modprobe acpi_call

call_wmbb() {
    local command=$1 argument=$2 response
    printf '%s\n' "\\_SB_.WMI_.WMBB 0 $command $argument" > /proc/acpi/call
    response=$(/usr/bin/tr -d '\000' < /proc/acpi/call)
    printf '%s\n' "$response"
}

restore_auto() {
    local response
    response=$(call_wmbb 0x69 0x0F)
    printf 'Automatic fan mode response: %s\n' "$response"
    [[ $response == 0x69 ]]
}

read_fan_1() {
    local response value temperature level
    response=$(call_wmbb 0x63 0)
    [[ $response =~ ^0x[0-9a-fA-F]+$ ]] || { printf 'Invalid fan response: %s\n' "$response" >&2; exit 1; }
    value=$((response))
    temperature=$(((value >> 16) & 255))
    level=$(((value & 255) * 100 / 255))
    printf 'Fan 1: %d%% reported level, %d°C (raw %s)\n' "$level" "$temperature" "$response"
}

read_fan_1

# The independent systemd timer restores automatic control even if this shell
# exits unexpectedly after setting a manual value. It is scheduled first.
watchdog_unit="acer-fan-auto-restore-$(date +%s)-$$"
restore_command="printf '%s\\n' '\\_SB_.WMI_.WMBB 0 0x69 0x0F' > /proc/acpi/call"
/usr/bin/systemd-run --quiet --collect --unit="$watchdog_unit" \
    --on-active=20s /usr/bin/bash -c "$restore_command"
printf 'Automatic restore timer scheduled: %s (20 seconds)\n' "$watchdog_unit"

trap 'restore_auto || true' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

response=$(call_wmbb 0x68 0xFFFFFFFF)
[[ $response == 0x68 ]] || { printf 'Fan set command returned %s\n' "$response" >&2; exit 1; }
printf 'Maximum level requested for five seconds.\n'
/usr/bin/sleep 5
read_fan_1
restore_auto
trap - EXIT
printf 'Automatic fan mode restored. The timer will repeat the restore once.\n'
