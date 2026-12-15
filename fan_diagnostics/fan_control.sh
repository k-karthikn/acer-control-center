#!/usr/bin/bash
set -euo pipefail

# User-facing fan control. The root-owned helper validates every operation.
usage() {
    printf 'Usage: %s {status|max|auto|set 70..100}\n' "${0##*/}" >&2
    exit 2
}
case "${1-}" in
    status|max|auto) (( $# == 1 )) || usage ;;
    set)
        (( $# == 2 )) || usage
        [[ $2 =~ ^(70|75|80|85|90|95|100)$ ]] || usage
        ;;
    *) usage ;;
esac
exec /usr/bin/pkexec /usr/local/libexec/acer-fan-control "$@"
