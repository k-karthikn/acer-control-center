#!/usr/bin/bash
set -euo pipefail

(( EUID == 0 )) || { printf 'Root required\n' >&2; exit 1; }
(( $# == 1 )) || { printf 'Expected a private output directory\n' >&2; exit 2; }
output_dir=$1
[[ -d $output_dir && ! -L $output_dir ]] || exit 2

shopt -s nullglob
tables=(/sys/firmware/acpi/tables/DSDT /sys/firmware/acpi/tables/SSDT*)
for source in "${tables[@]}"; do
    [[ -f $source ]] || continue
    /usr/bin/install -m 0644 -- "$source" "$output_dir/${source##*/}.aml"
done
