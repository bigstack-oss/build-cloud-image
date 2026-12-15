#!/bin/sh
set -eu

# Cover both legacy sources.list and deb822 ubuntu.sources before running APT.
# Leave security.ubuntu.com and third-party repositories unchanged.
for source in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
  [ -f "$source" ] || continue
  sed -E -i 's|https?://([[:alnum:]-]+\.)*archive\.ubuntu\.com/ubuntu|http://tw.archive.ubuntu.com/ubuntu|g' "$source"
done
