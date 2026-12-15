#!/usr/bin/bash
set -euo pipefail

# Reinstall the Acer Aspire Lite AL15-52 keyboard, fan, and GUI controls.
# Run as the desktop user: ./setup.sh (Polkit authorizes installation once).

usage() {
    printf 'Usage: %s [--dry-run]\n' "${0##*/}" >&2
    exit 2
}

case "${1-}" in
    '') dry_run=0 ;;
    --dry-run) (( $# == 1 )) || usage; dry_run=1 ;;
    *) usage ;;
esac

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
model=$(< /sys/class/dmi/id/product_name)
[[ $model == 'Aspire Lite AL15-52' ]] || {
    printf 'This setup is for Acer Aspire Lite AL15-52; found: %s\n' "$model" >&2
    exit 1
}
command -v pacman >/dev/null || { printf 'This setup needs Arch/CachyOS pacman\n' >&2; exit 1; }

pkgbase_file="/usr/lib/modules/$(uname -r)/pkgbase"
[[ -r $pkgbase_file ]] || {
    printf 'Cannot identify the running kernel package: %s\n' "$pkgbase_file" >&2
    exit 1
}
kernel_pkgbase=$(< "$pkgbase_file")
[[ $kernel_pkgbase =~ ^[a-z0-9][a-z0-9._+-]*$ ]] || {
    printf 'Unexpected kernel package name: %s\n' "$kernel_pkgbase" >&2
    exit 1
}
packages=(polkit dkms acpi_call-dkms "$kernel_pkgbase-headers" python tk xorg-xwayland)

if (( dry_run )); then
    printf 'Packages: %s\n' "${packages[*]}"
    printf 'Install root-owned helpers, Polkit rules, CLI wrappers, and GUI.\n'
    printf 'Keep Hyprland keybindings unchanged.\n'
    exit 0
fi

if (( EUID != 0 )); then
    if command -v pkexec >/dev/null; then
        exec /usr/bin/pkexec /usr/bin/bash "$source_dir/setup.sh"
    elif command -v sudo >/dev/null; then
        exec /usr/bin/sudo /usr/bin/bash "$source_dir/setup.sh"
    else
        printf 'Install polkit or sudo before running setup.\n' >&2
        exit 1
    fi
fi

if [[ -n ${PKEXEC_UID-} ]]; then
    target_user=$(/usr/bin/getent passwd "$PKEXEC_UID" | /usr/bin/cut -d: -f1)
else
    target_user=${SUDO_USER-}
fi
[[ -n $target_user && $target_user != root && $target_user =~ ^[a-z_][a-z0-9_-]*$ ]] || {
    printf 'Run ./setup.sh as your normal desktop user, not directly as root.\n' >&2
    exit 1
}
target_home=$(/usr/bin/getent passwd "$target_user" | /usr/bin/cut -d: -f6)
target_group=$(/usr/bin/id -gn "$target_user")
[[ -n $target_home && -d $target_home ]] || {
    printf 'Cannot find home directory for %s\n' "$target_user" >&2
    exit 1
}

for required in \
    keyboard_backlight/acer-kbd-control \
    keyboard_backlight/50-acer-kbd-control.rules \
    keyboard_backlight/kbd_backlight.sh \
    fan_diagnostics/acer-fan-control \
    fan_diagnostics/50-acer-fan-control.rules \
    fan_diagnostics/fan_control.sh \
    gui/acer_control_center.py \
    gui/acer-control-center.desktop; do
    [[ -f $source_dir/$required ]] || {
        printf 'Missing setup file: %s\n' "$source_dir/$required" >&2
        exit 1
    }
done

printf 'Installing required packages...\n'
/usr/bin/pacman -S --needed --noconfirm "${packages[@]}"

printf 'Installing control helpers and launcher...\n'
/usr/bin/install -D -o root -g root -m 0755 \
    "$source_dir/keyboard_backlight/acer-kbd-control" /usr/local/libexec/acer-kbd-control
/usr/bin/install -D -o root -g root -m 0755 \
    "$source_dir/fan_diagnostics/acer-fan-control" /usr/local/libexec/acer-fan-control
/usr/bin/install -D -o root -g root -m 0755 \
    "$source_dir/keyboard_backlight/kbd_backlight.sh" /usr/local/bin/acer-kbd
/usr/bin/install -D -o root -g root -m 0755 \
    "$source_dir/fan_diagnostics/fan_control.sh" /usr/local/bin/acer-fan
/usr/bin/install -D -o root -g root -m 0755 \
    "$source_dir/gui/acer_control_center.py" /usr/local/bin/acer-control-center
/usr/bin/install -D -o root -g root -m 0644 \
    "$source_dir/gui/acer-control-center.desktop" \
    /usr/local/share/applications/acer-control-center.desktop

rule_tmp=$(/usr/bin/mktemp)
trap '/usr/bin/rm -f -- "$rule_tmp"' EXIT
for component in kbd fan; do
    if [[ $component == kbd ]]; then
        rule_source="$source_dir/keyboard_backlight/50-acer-kbd-control.rules"
        rule_dest=/etc/polkit-1/rules.d/50-acer-kbd-control.rules
    else
        rule_source="$source_dir/fan_diagnostics/50-acer-fan-control.rules"
        rule_dest=/etc/polkit-1/rules.d/50-acer-fan-control.rules
    fi
    /usr/bin/sed "s/subject.user === \"karthi\"/subject.user === \"$target_user\"/" \
        "$rule_source" > "$rule_tmp"
    /usr/bin/grep -Fq "subject.user === \"$target_user\"" "$rule_tmp" || {
        printf 'Failed to configure Polkit account in %s\n' "$rule_source" >&2
        exit 1
    }
    /usr/bin/install -D -o root -g root -m 0644 "$rule_tmp" "$rule_dest"
done

# Preserve the working Hyprland script path without editing any keybindings.
hypr_script="$target_home/.config/hypr/custom/scripts/kbd_backlight.sh"
/usr/bin/runuser -u "$target_user" -- /usr/bin/mkdir -p \
    "$target_home/.config/hypr/custom/scripts"
if [[ -e $hypr_script ]] && ! /usr/bin/cmp -s \
    "$source_dir/keyboard_backlight/kbd_backlight.sh" "$hypr_script"; then
    backup="${hypr_script}.backup-$(/usr/bin/date +%Y%m%d-%H%M%S)"
    /usr/bin/cp -p -- "$hypr_script" "$backup"
    /usr/bin/chown "$target_user:$target_group" "$backup"
    printf 'Saved previous keyboard script to %s\n' "$backup"
fi
/usr/bin/install -o "$target_user" -g "$target_group" -m 0755 \
    "$source_dir/keyboard_backlight/kbd_backlight.sh" "$hypr_script"

if ! /usr/bin/modprobe acpi_call; then
    if [[ ! -d /usr/lib/modules/$(uname -r)/build ]]; then
        printf 'Matching headers for the running kernel are unavailable. Reboot, then rerun ./setup.sh.\n' >&2
        exit 1
    fi
    printf 'Building the ACPI helper for the current kernel...\n'
    /usr/bin/dkms autoinstall -k "$(uname -r)"
    /usr/bin/modprobe acpi_call
fi
[[ -e /proc/acpi/call ]] || { printf 'acpi_call did not create /proc/acpi/call\n' >&2; exit 1; }
/usr/bin/python -c 'import tkinter'

printf '\nSetup complete for %s.\n' "$target_user"
printf 'Launch the GUI: acer-control-center\n'
printf 'Terminal controls: acer-kbd ... and acer-fan ...\n'
