# What is proved

`bazel build //crates/...` checks the proofs. Bazel is the version of `.bazelversion`, and Rattle's repository lies beside this
one. The first build takes about 3 minutes with 56 threads, and 13 GB of memory. `build.sh` checks no proof.

**Proved** of the crates that have a `BUILD.bazel`, tests included: no undefined behaviour. Whatever bytes come in, the code reads
and writes only its own memory, with no use after free and no data race. That is what Rattle's Rust dialect proves without contracts.

**Proved** of the marks of a member's votes (`Marks` in `profile/src/views.rt`), for all values:

- `vote(view)` says yes only if the view is above each view that was marked before: with a vote, a vote to commit, a Timeout or the floor. `commit(view)`
  the same, but the first vote may have been in the same view. A yes marks the view.
- `vote`, `commit` and `give_up` lower no mark, whatever they say. After `give_up(view)` the mark of Timeouts is at `view` or above.
- So for one and the same `Marks`, of two times that `vote` says yes, the second is for a later view. The same goes for `commit`. After a yes of `commit`, `vote` says
  yes only above that view, and after `give_up` only above the view given up. Four functions in `view_tests.rt` put the steps together, each for one order of calls.

**Not proved**:

- **That a member votes rightly.** `Member` asks `vote` and `commit` before it signs, but no contract says so, nor that it signs only once the marks are
  durable, that a start finds the marks that it wrote, or what `merge` gives. The rules for locks, for certificates and for finality have no contract either, so
  neither safety nor progress of the chain is proved. The tests, the simulators and `trial-mutants.sh` speak for them.
- That anything else is correct. No other function has a contract. Nothing says that decoding inverts encoding, or that a forged
  signature is refused. Only the tests speak for that.
- That the code doesn't panic, end or run for ever. In this dialect an overflow or an index out of bounds panics.
- What `build.sh` builds. It uses the same sources, but skips the proofs, and so gives no guarantee.

**Trusted**: what [Rattle's threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md) lists, such as AnTT's
kernel, the front end, the models of x86 and Linux, and the build. There is no `unsafe` code of our own in Rattle.

**One axiom**, in each program that recovers signers: that `n42_recover_eight`, which is C (`crates/secp/src/eight.c`), touches only the memory that it is given, may
run on several threads at once, and returns. No proof checks that. If it is false, nothing above holds for these programs. Even if it holds, their verdict is about
the code before the compiler's last steps, and not about the executable: the backend, the link, libc and the compiler of the C are trusted too. The proofs of the libraries don't need it.

`bazel-rules.sh` writes the file of a new crate. Most crates need nothing by hand. Where the compiler leaves a goal, the crate's `proofs/Lib.antt` answers it. So far that is only
the form of the request of `poll` in `stream` and `peers`.
