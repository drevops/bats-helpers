#!/usr/bin/env bash
# Fixture script to print the bytes that a terminal delivers.
# LCOV_EXCL_START

# Raw mode delivers the control characters instead of acting on them.
stty raw -echo

printf '%b' "${KEYS_MODE-}"
printf 'Press keys'

bytes="$(dd bs=1 count="${KEYS_COUNT}" 2>/dev/null | od -An -tx1 | tr -d ' \n')"

stty sane
printf '\nbytes: %s\n' "${bytes}"
# LCOV_EXCL_STOP
