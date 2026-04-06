#!/bin/bash

set -u

lines="$(/usr/sbin/ioreg -lw0 | /usr/bin/grep -i '"enableDither"' || true)"

if [ -z "$lines" ]; then
  /bin/echo "enableDither not found" >&2
  exit 1
fi

has_yes=0
has_no=0

while IFS= read -r line; do
  case "$line" in
    *'= Yes'*)
      has_yes=1
      ;;
    *'= No'*)
      has_no=1
      ;;
  esac
done <<EOF
$lines
EOF

if [ "$has_no" -eq 1 ] && [ "$has_yes" -eq 0 ]; then
  /bin/echo "No"
  exit 0
fi

if [ "$has_yes" -eq 1 ]; then
  /bin/echo "Yes"
  exit 0
fi

/bin/echo "unable to parse enableDither" >&2
exit 1
