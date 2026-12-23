#!/bin/bash
# rules.sh: writes the Bazel file of each crate in crates.list that has none, and lets the default tactic try its goals.
grep -v '^#' crates.list | while read -r name kind deps; do
  [ -n "$name" ] || continue; f=crates/$name/BUILD.bazel; [ -e "$f" ] && continue
  rule=rattle_library; [ "$kind" = lib ] || rule=rattle_binary
  { printf 'load("@rattle//bazel:rules.bzl", "%s")\n\n%s(\n    name = "%s",\n    const_eval = True,\n    visibility = ["//visibility:public"],\n    deps = [\n' $rule $rule "$name"
    for d in $deps; do printf '        "//crates/%s",\n' "$d"; done | sort; printf '        "@rattle//library/std",\n    ],\n)\n'; } > "$f"
  mkdir -p "crates/$name/proofs"; [ -e "crates/$name/proofs/Lib.antt" ] || cp crates/store/proofs/Lib.antt "crates/$name/proofs/"; echo "$name"
done
