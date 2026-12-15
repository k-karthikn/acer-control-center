#!/usr/bin/bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
for program in pkexec iasl python3; do
    command -v "$program" >/dev/null || { printf 'Missing: %s\n' "$program" >&2; exit 1; }
done

# A private temporary directory keeps firmware data (which may contain machine
# identifiers) out of the project and out of accidental commits.
output_dir=$(mktemp -d /tmp/acer-fan-acpi.XXXXXXXX)
mkdir -m 700 "$output_dir/tables"

if ! pkexec /usr/bin/bash "$script_dir/copy_tables_root.sh" "$output_dir/tables"; then
    rm -rf -- "$output_dir"
    exit 1
fi

shopt -s nullglob
tables=("$output_dir"/tables/*.aml)
(( ${#tables[@]} > 0 )) || { printf 'No ACPI tables copied\n' >&2; exit 1; }

if ! iasl -d "$output_dir/tables/DSDT.aml" > "$output_dir/iasl.log" 2>&1; then
    printf 'DSDT disassembly failed; inspect %s/iasl.log\n' "$output_dir" >&2
    exit 1
fi
for table in "${tables[@]}"; do
    [[ ${table##*/} == DSDT.aml ]] && continue
    if ! iasl -d "$table" >> "$output_dir/iasl.log" 2>&1; then
        printf 'Warning: could not disassemble %s; see iasl.log\n' "${table##*/}" >&2
    fi
done

python3 "$script_dir/summarize_acpi.py" \
    "$output_dir/tables/DSDT.dsl" "$output_dir/fan-methods.md"

printf 'Private ACPI dump: %s\n' "$output_dir"
printf 'Readable fan summary: %s/fan-methods.md\n' "$output_dir"
printf 'Full disassembly: %s/tables/DSDT.dsl\n' "$output_dir"
printf 'Only DSDT and SSDT tables were copied; MSDM was excluded.\n'
