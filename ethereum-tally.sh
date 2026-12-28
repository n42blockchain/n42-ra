#!/bin/bash
# ethereum-tally.sh LOG: adds up what the tests of eth_block printed in LOG, and compares it with ethereum-tally.txt: how many tests
# ran, and which rule refused how many wrong blocks and transactions of each kind. Tests that didn't run are a difference too.
set -euo pipefail
awk '$1 == "ethereum" { n = $2; sub(/^ethereum [0-9]+ /, ""); all[$0] += n } END { for (what in all) print all[what], what }' "$1" |
  LC_ALL=C sort -k 2 | diff <(grep -v '^#' "$(dirname "$0")/ethereum-tally.txt") -
