# Known limits

- **The safety of the consensus isn't proved.** Proved is one small part: the marks of a member's votes allow no two votes in one view. That a member asks them,
  and that it locks and commits rightly, rests on tests alone. [PROOFS.md](PROOFS.md) says what is covered. What `build.sh` builds has no guarantee.
- **Signing may leak through timing.** The source of `crypto`, `bls` and `secret.rt` of `secp` takes the same steps for
  every secret, but nothing checks the compiled code. Use throwaway test keys only.
- **Secret keys stay in memory.** Nothing wipes them after use.
- **The last commit can vanish silently if the disk damages it.** No later record says that it was durable. `Recovered`
  reports the bytes left out. Nothing may assume that the log holds all that another file refers to.
- **A key is guarded by its folder.** The lock is on the folder and not on the key, so a copied or restored folder can
  sign twice. Never copy one, and never restore a backup of it.
- **A failed sync of a folder's names is trusted when the process starts again.** File systems with a journal stop after
  such a failure, but nothing here checks that.
- **`n42` doesn't watch how full its disk is.** It goes on until a write fails, and then it ends. The first chain's node ended while there was still room.
- **Nothing removes old blocks from the disk,** and the hash of each final block stays in memory.
- **Evidence of double votes is incomplete.** Only the member that receives both votes can see them, it doesn't compare
  votes from a view before the voter's latest, and it keeps what it finds in a file, once for each member. Nothing acts
  on that.
- **Profile 1's genesis files don't prove that members hold their BLS keys.** Without that one member can forge joined
  signatures. The standard's draft 2 of `blsPop` fixes it; `bls` can make and check such proofs, `profile` can't read them.
- **`stream` has fixed windows.** A stream gets at most a window for each round trip. `peers` takes 16 MiB, and the
  smaller default is 256 KiB. The other clients let theirs grow.
- **`stream` ends no silent connection by itself.** `peers` does, after 40 s, but only quick tests exist: none waits for
  that time.
- **JSON-RPC is there in part, and only with `--http PORT`, on 127.0.0.1.** The state is there after each of the last 256
  final blocks, and after none before the last start: a question about an older one gets the error 4444, which says
  which ones there are. What those blocks replaced is in memory, up to about a million values or 200 MiB: at 480 million gas, 8 blocks full of
  the cheapest writes can reach that, and then fewer states are kept. Receipts and logs are kept only while `--http` is on, and not of a block with
  more than 8 MiB of them, which needs over 60 million gas. The others are missing, and a question about them gets an error too, or `null` if it names a transaction. They are never
  removed, all their places are in memory, and a start reads them all. On disk they take about 160 bytes a transaction, by 3232 small ones
  in 237 blocks. A fault of their disk stops the member, as any other does.
  Questions run on the thread that runs the blocks: one of them can hold it for a call of a block's gas, and all together for a
  fifth of the time. There are at most 32 callers, 1 MiB in a question, 100,000 blocks, 10,000 logs and about 16 MiB in an answer.
  Pages in a browser get none. `pending` is the same as `latest`, except for a nonce, which counts the pool.
  `eth_syncing` relies on the heights that peers tell, which may be old. `n42_getProof` gives the proofs of the state's binary tree, as n42-rs does, not of a
  key that isn't there, and not after the latest final block, as no final header has that root yet. The hashes that it needs are kept only while `--http` is on, 64 KiB for
  2048 writes, so a member has to have it from its first start. `eth_getProof` isn't there, as Ethereum's form can't show this tree. Not there yet: `trace_*` but `trace_transaction` and `trace_block`,
  and all of `debug_*` but the four `getRaw...` and `traceTransaction`, `traceBlockByNumber`, `traceBlockByHash` and `traceCall`. The four know only the
  `callTracer`, without logs. All of these run a block again whose state before is kept. A call that halted has no reason but "execution halted",
  and calls that take more than 8 MiB together get an error. A raw receipt has the form over
  which the next header's root is made, without a type and a bloom.
  Calls with overrides of the state, authorizations or blobs get an error. Nothing here signs, and nothing will.
- **`peers` has one lock for its router.** RPCs are read and hashed, and long messages framed, outside of it. A vote
  still can't overtake a block that is already on its way on the same stream.
- **A member that catches up gives no votes for blocks.** It votes only for what it ran itself. So it counts as one of the t members that may fail.
- **A snapshot holds up a member's work with blocks.** `n42` writes the whole state after every 500 final blocks, on the thread that checks, runs
  and builds blocks. With many accounts that can cost a view. What the next line says of the size of the state is so for `n42` too.
- **`follow` holds the whole state in memory.** With `--keep` it writes all of it to the disk after every 500 blocks, and
  waits for that. A state of more than 256 MiB gets no snapshot, so a start takes longer and longer. Nothing removes old
  blocks, and a start reads all of them. If a fault of this program made a wrong state, it stays in the snapshots after the
  fault is mended, so the folder has to go then.
- **`follow --live` runs a block only when a certificate makes it final,** so it is behind by that much. It gets no
  further if 1 GiB of blocks follow each other of which none shows a certificate. If its own line is slow, it may ask up
  to four peers for the same blocks.
- **No real power loss was tested.** Only the simulated disk has them.
- **`member` can wait for ever for a block that nobody has.** A member that lost its record of votes signs nothing until it
  has the block of its lock, and a floor from its operator doesn't change that, as it may have helped to commit the block.
  If a quorum needs this member, the chain stands. Ruling 52 (i) gives the operator a word for a lost block, which isn't
  built yet.
- **Nobody may put back a copy of a member's folder, or of a file in it.** An older record forgets votes, and the member
  could vote twice. Some such copies are noticed, but not all of them.
- **`pool` can be filled by whoever pays a little.** Only `n42` has it, for throwaway chains. A sender pays for the gas that a
  transaction uses, but a block counts what it declares. So about 15 accounts can fill a block of 480M gas almost for
  nothing, and one account a block of 30M. Only the chain's rules could end that. Anybody can also send in an old
  authorization of another account, which keeps that account out of the same block. It gets in after two blocks at most, but
  only if the makers of the blocks pick as `pool` does.
- **The simulator says little of how fast a member recovers.** It calls a member stuck after 1120 delays. The slowest that
  was seen needed 450, so a fault that only makes members slower could pass.
- **Strangers can still cost a member of `n42` some time.** Its answers to questions for certificates and reports cost signatures, and
  only their number is limited. How much that is hasn't been measured. Members have to be named in the command line, or false
  messages from their address, also of others there, shut them out for up to a minute.
- **`n42` ends if the computer's clock goes back by more than a second.** Its deadlines would be too far away. A start with the right time
  goes on. If it jumps forward, the member gives up its view once.
- **The same message can't go out twice by gossip within 30 s,** as the standard has it. A member that connects
  meanwhile doesn't get it, unless nobody at all was there to get it. `n42` gives Timeouts that it repeats to each peer directly. With a client that doesn't take those, the way out of a
  view can take about 30 s longer after a start.
- **A new name costs a stranger nothing.** `n42` limits what false messages cost by connection and by address. Many addresses at once
  could still slow a member down. A peer that is named in the command line isn't sent away
  for false messages, but it is shut out for a minute if it gives a wrong block or breaks the rules of GossipSub. Whoever shares
  the address of a member can take the 8 places for callers from there.
- **`n42` needs a full mesh.** It passes on no message of others, so each member has to be connected with each other one.
