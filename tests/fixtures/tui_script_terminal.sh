#!/usr/bin/env bash
# Fixture script to report the terminal it runs in.
# LCOV_EXCL_START

for descriptor in 0 1 2; do
  [ -t "${descriptor}" ] && echo "terminal: ${descriptor}"
done

echo "size: $(stty size)"
echo "variables: ${TERM-} ${COLUMNS-unset} ${LINES-unset} ${LC_CTYPE-unset}"
echo "arguments: $#"

echo "controlling terminal" >/dev/tty

exit "${TERMINAL_STATUS:-0}"
# LCOV_EXCL_STOP
