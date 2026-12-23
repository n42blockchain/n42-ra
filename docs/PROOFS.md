# What is proved

`bazel build //crates/...` checks the proofs. Bazel is the version of `.bazelversion`, and Rattle's repository lies beside this
one. The first build takes about 3 minutes with 56 threads, and 13 GB of memory. `build.sh` checks no proof.

**Proved** of the crates that have a `BUILD.bazel`, tests included: no undefined behaviour. Whatever bytes come in, the code reads
and writes only its own memory, with no use after free and no data race. That is what Rattle's Rust dialect proves without contracts.

**Not proved**:

- **Anything about consensus.** No rule of voting, locking or finality is proved.
- That anything else is correct. One function has a contract so far: `for_linux` of `node` gives Linux only paths that end at
  their first zero and fit. Before that, a path with a zero in it would have been read wrongly. Nothing says that decoding inverts encoding, that a member votes
  once in a view, or that a forged signature is refused. Only the tests speak for that.
- That the code doesn't panic, end or run for ever. In this dialect an overflow or an index out of bounds panics.
- What `build.sh` builds. It uses the same sources, but skips the proofs, and so gives no guarantee.

**Trusted**: what [Rattle's threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md) lists, such as AnTT's
kernel, the front end, the models of x86 and Linux, and the build. There are no axioms, and no `unsafe` code of our own.

`bazel-rules.sh` writes the file of a new crate. Most crates need nothing by hand. Where the compiler leaves a goal, the crate's `proofs/Lib.antt` answers it. So far that is only
the form of the request of `poll` in `stream` and `peers`, and what the loop of `for_linux` keeps.
