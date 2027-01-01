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

**Proved** of the highest certificate that a member goes by (`Lock` in `member/src/lock.rt`): its view never goes down, as only `raise` changes it. This says
nothing of the lock in the member's record.

**Proved** of the record as it is written (`RecordFile::write` in `keep/src/record.rt`): no mark and no view of its lock goes down, whatever record is given. That the disk
then has these bytes is trusted.

**Proved** of some decoders, for any bytes: they always end and never panic, unless memory or stack run out. These are `Reader` in `prim`, a certificate, a certificate of Timeouts and a member's message (`Message::decode`) in `profile`, and
a member's record in `keep`, with the SHA-256 of its checksum. Also the reader of RLP in `profile`, which
transactions and all that other clients of Ethereum send go through, and the packets and records of Discovery v4 and v5 in `eth_wire`, but not what is done with them.

**Proved** of the view, the four marks and the count of Timeouts in that record: `write_numbers` and `read_numbers` keep to one description of the bytes, `written` in
`keep/specs/Lib.antt`. The rest of the record, and that no two lists of numbers have the same bytes, only the tests show.

**Shown by the types**, as other code doesn't compile (`member/src/waiting.rt`): a member signs a vote or a vote to commit only with a permit, which is good for
one signature, one view and one block. It is made as the marks say yes, and handed out once the disk reports the record of those marks. A Timeout is signed
only for a view up to the last one that a durable record gave up. That the disk tells the truth is trusted, and that the marks are those of the record is
up to `Member`. In the simulator this takes 2 % more CPU time, which is at most 0.3 microseconds for a member and view.

**Not proved**:

- **That a member votes rightly.** `Member` asks many rules before it signs, such as those for locks and for certificates, that a member that abstains is
  silent, and when a Timeout for a lower view helps those behind. None of them has a contract, nor has finality, or that a start finds the marks that it
  wrote. So neither safety nor progress of the chain is proved. The tests, the simulators and `trial-mutants.sh` speak for them.
- That anything else is correct. No other rule has a contract. Nothing says that decoding inverts encoding, or that a forged
  signature is refused. Only the tests speak for that.
- That the rest of the code doesn't panic, end or run for ever. In this dialect an overflow or an index out of bounds panics.
- What `build.sh` builds. It uses the same sources, but skips the proofs, and so gives no guarantee.

**Trusted**: what [Rattle's threat model](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md) lists, such as AnTT's
kernel, the front end, the models of x86 and Linux, and the build. There are no axioms, and no `unsafe` code of our own.

`bazel-rules.sh` writes the file of a new crate. Most crates need nothing by hand. Where the compiler leaves a goal, the crate's `proofs/Lib.antt` answers it. So far that is only
the form of the request of `poll` in `stream` and `peers`.
