#!/usr/bin/env bash
# Fixture script to test a menu driven with single keys.
# LCOV_EXCL_START

trap 'echo "Interrupted at ${items[selected]}"; exit 3' INT

items=("First" "Second" "Third")
selected=0

echo "Pick an item"

while true; do
  printf '> %s\n' "${items[selected]}"

  IFS= read -rsn1 key

  if [ "${key}" = $'\e' ]; then
    read -rsn2 -t 1 rest
    key="${key}${rest}"
  fi

  case "${key}" in
    $'\e[A' | $'\eOA') selected=$(((selected + 2) % 3)) ;;
    $'\e[B' | $'\eOB') selected=$(((selected + 1) % 3)) ;;
    '') break ;;
  esac
done

echo "Selected ${items[selected]}"
# LCOV_EXCL_STOP
