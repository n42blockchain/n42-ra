#!/bin/bash
# table.sh [fix]: checks that docs/HOTSTUFF2.md gives the right line for each function that it names.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
table=docs/HOTSTUFF2.md bad=0 count=0
while read -r file line name; do
  source=crates/${file%/*}/src/${file#*/}
  right=$(grep -nE "^ *(pub )?fn $name\(|^ *(pub )?fn $name<" "$source" | cut -d: -f1 || true)
  count=$((count + 1))
  [[ $right =~ ^[0-9]+$ ]] || { echo "$source has no single function $name" >&2; exit 1; }
  if [ "$right" != "$line" ]; then
    if [ "${1:-}" = fix ]; then sed -i "s|$file:$line \`$name\`|$file:$right \`$name\`|g" "$table"
    else echo "$name is at $source:$right, not $line" >&2; bad=1; fi
  fi
done < <(grep -oE '[a-z]+/[a-z0-9]+\.rt:[0-9]+ `[a-z_]+`' "$table" | tr -d '`' | sed 's/\.rt:/.rt /' | sort -u)
[ $count -gt 20 ] || { echo "the table names only $count functions" >&2; exit 1; }
[ $bad = 0 ] || { echo "run ./table.sh fix" >&2; exit 1; }
echo "$count functions are where the table says"
