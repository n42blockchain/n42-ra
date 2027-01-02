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
  A member that hears its own key in a later view than its record knows of stops for good. One that lost its record before
  waits the first time for a commit above that, which doesn't show that no other process runs. That limits the harm and doesn't
  prevent it. After a restart it doesn't compare the blocks that it signed before.
- **A failed sync of a folder's names is trusted when the process starts again.** File systems with a journal stop after
  such a failure, but nothing here checks that.
- **`n42` ends before the disk is full.** With less than 10 GiB left it says so every 10 s, and with less than 5 GiB, or what `--room` says, it signs no more, ends with 1 and leaves the reason in `stop_reason.txt`. Without that room it doesn't start. It looks every 3 s, so a disk that others fill faster can still make a write fail, which ends it too.
- **A leader's block may come straight from it** (`/rpc/block_push/1/ssz_snappy`), one at a time from each peer that has a name here, and up to 64 MiB. The names are what the operator gave: nothing here ties the
  key of a connection to a member. This node itself gives its blocks only on the topic and to those who ask.
- **Old blocks stay on the disk, unless `--keep BLOCKS` says how many of the last ones are enough.** Then files of 64 MiB with only older blocks go, and so do their receipts, at a snapshot
  every 500 blocks. Peers can't get them here any more, and a question for one gets the error 4444. If the state is damaged later, the folder is of no use, as the first blocks can't
  run again. So some members of a chain should keep all. The hash of each final block, and where it began, stay in memory in any case. That is about 100 bytes for each block, or 150 with `--http` and receipts, as measured from 100,000 to 1,000,000 blocks, and it never gets less. A start reads them all: 8 s for 1,000,000 blocks, or 14 s with those two. With a block every 8 s that makes about 0.4 to 0.6 GB more memory and 32 to 55 s more at a start for each year, reckoned from these figures.
- **A snapshot has at most 1 GiB.** It takes 288 bytes for each 2048 writes ever made, so with 100 writes a block it comes to that after about 19 years of 8 s blocks, or 5 of 2 s, but with 10,000
  after 70 days or 18. From three quarters of it on the node says so every 500 blocks. After that it goes on, but a start runs all blocks since the last snapshot again, and nothing old goes from the disk any more.
- **A long snapshot holds up blocks.** The thread that runs them writes it, which took 0.5 s for 128 MiB, 0.9 s for 256 MiB and 4.8 s for 1 GiB when measured, with three times that in memory.
- **A start doesn't read the blocks before the last snapshot again.** If the disk has damaged one, nobody hears of it until a peer or a program asks for it, and then it counts as not here.
- **The list of all blocks has one copy**, in `blocks` beside the state, with a check for each line. If one is damaged, all blocks run again. With `--keep` they can't, and the folder is of no use.
- **The room of old entries comes back only in part.** Old twigs with few live entries are packed into `packed` beside the state, 8 after each commit, and lose their old room after the next snapshot.
  - One that was packed when a crash or an error came before that snapshot may keep its old room for ever, if some of its entries die before the next start.
  - One that is packed isn't packed again, so a page or a few stay for it even if nothing in it is live any more. Its leaves take 64 KiB anyway.
  - Where the file system can't give back a part of a file, nothing gets smaller, and each start packs the same twigs again.
  - Peers may ask for the state after a block up to 256 blocks back. Once the old room of a twig is gone, a member can't give that twig as it was, if an entry that was live then is dead now, and says that it isn't available. The answer is never wrong. With full blocks the snapshots come much faster than each 256 blocks, so this happens more often.
- **There is no way back to a version with another form of the snapshot.** A folder without its first blocks, by `--keep` or an import, only starts with the version that wrote its snapshot. A later one
  refuses it and leaves it as it was. But an earlier one may write genesis over its state before it stops.
- **Evidence of double votes is incomplete.** A message with a false certificate isn't looked at, though its signature may be true. A member compares
  the votes that it passes on or collects, only if the view is one of the last twelve, and as a leader only if the first came in time. It keeps at most 16 cases of each member
  in `equivocations.jsonl`. Nothing acts on that.
- **Profile 1's genesis files don't prove that members hold their BLS keys.** Without that one member can forge joined
  signatures. The standard's draft 2 of `blsPop` fixes it; `bls` can make and check such proofs, `profile` can't read them.
- **`stream` has fixed windows.** A stream gets at most a window for each round trip. `peers` takes 16 MiB, and the
  smaller default is 256 KiB. The other clients let theirs grow.
- **`stream` ends no silent connection by itself.** `peers` does, after 40 s, but only quick tests exist: none waits for
  that time.
- **A node without a member's key needs somebody who lets it in.** Without the line `bls` in its file with keys, `n42` follows the
  chain and answers questions, and signs nothing. Members let in only the peers that they name, so one of them, or another such node, has to
  name it. It checks all votes that it hears, though it needs only blocks and commits.
- **Only accounts can be safe from quantum computers, and only with transactions of type 5.** `config.pqTxBlock` in the genesis file names the first block that may have them; without it a chain has none. They carry a key and
  a signature of padded Falcon-512, which `n42` checks and never makes. Falcon's standard isn't final, and this claims no conformity to it. The votes of the members, the connections between nodes and all other accounts aren't
  safe in this way. The key and the signature, 1,563 bytes, cost no gas. In place of that a block holds one for each 80,000 of its gas limit at most.
- **JSON-RPC is there in part, and only with `--http PORT`, on 127.0.0.1.** The state is there after each of the last 256
  final blocks, and after none before the last start: a question about an older one gets the error 4444, which says
  which ones there are. What those blocks replaced is in memory, up to about a million values. These took 80 MB, as measured
  with made-up blocks of 4,000 and of 40,000 writes, and not yet with other clients. Full blocks of 480 million
  gas with the cheapest writes leave only about 8 states. Receipts and logs are kept only while `--http` is on, and not of a block with
  more than 8 MiB of them, which needs over 60 million gas. The others are missing, and a question about them gets an error too, or `null` if it names a transaction. They are never
  removed but by `--keep`. The places of the last 262,144 transactions are in memory, those of older ones in files, and a start reads all receipts and makes these files again. On disk they take about 160 bytes a transaction, by 3232 small ones
  in 237 blocks. A fault of their disk stops the member, as any other does.
  Questions run on the thread that runs the blocks: one of them can hold it for a call of a block's gas, and all together for a
  fifth of the time. Under a flood of such calls an answer took up to 15 s, and the member still led in time. There are at most 32 callers, and others are refused, 1 MiB in a question, which may come as gzip, without a name in its head, and counts unpacked, 100,000 blocks, 10,000 logs and about 16 MiB in an answer.
  A question over HTTP has to come whole within a minute and a half. But a caller that takes a long answer slowly can keep its place for as long as each 30 s take a part of it.
  Pages in a browser get none. `pending` is the same as `latest`, except for a nonce, which counts the pool.
  `eth_syncing` relies on the heights that peers tell, which may be old. `n42_getProof` gives the proofs of the state's binary tree, as n42-rs does, not of a
  key that isn't there, and not after the latest final block, as no final header has that root yet. The hashes that it needs are kept only while `--http` is on, 64 KiB for
  2048 writes, so a member has to have it from its first start. `eth_getProof` isn't there, as Ethereum's form can't show this tree.
  Traces are there with geth's `callTracer`, `prestateTracer` and log of opcodes, or as Parity's kind `trace`, and with nothing else. All of these run a block again whose state before is kept. That took at most 2 ms for blocks of 28 million
  gas that wrote many slots, with 9 to 13 calls; blocks of many small calls weren't measured. Calls that take more than 8 MiB together get an error.
  Estimates may differ between clients: some give the least gas that suffices, some allow 1.5 % more, some give at least 21000.
  Calls with blobs, a price for them, or a moved or replaced precompile get an error. Nothing here signs, and nothing will.
- **JSON-RPC follows Ethereum's [execution-apis](https://github.com/ethereum/execution-apis),** and geth or reth where that says nothing. It differs on purpose in this:
  - A block shows its header's own fields, so that anybody can compute its hash: `sha3Uncles` is zero, `mobileRegistryRoot` is one more, and `withdrawals` are rewards, in gwei and with twice the block's number and the place as `index`, so that no two in the chain have the same. `withdrawalsRoot` is of the block's own bytes, which have the place alone and wei.
  - `eth_createAccessList` doesn't name the block's maker unless its slots are read, as every call reads that account to pay it.
  - `eth_capabilities` counts a transaction as gone if its receipt is, as nobody finds it by its hash then. The state is there for 256 blocks, or for fewer if these changed much, as `oldestBlock` shows.
  - `eth_config` gives the genesis file's numbers for blobs, though no block may have any, and leaves out the contract for deposits, as only a genesis file could put one there.
  - `eth_sendRawTransactionSync` waits 20 s at most, and takes one of the 32 places for callers as long. A nonce with a gap before it waits too, and has no error of its own.
  - `eth_simulateV1` shows blocks as this chain has them, so `stateRoot`, `gasUsed`, `receiptsRoot`, `logsBloom` and `requestsHash` of each are those after the block before it. The state's root after a
    simulated block isn't computed, so from the second one on `stateRoot` is zero, and `hash` is that of such a header. `mixHash` stays zero, also with another `prevRandao`, `parentBeaconBlockRoot` is zero, and
    there are no rewards. All calls together may use the gas of one `eth_call`, 2^24 for their work, and get the error -38026 beyond that. So does a call that names more gas than is left, and one that names none has what is left. No more than 256 blocks, 8 MiB of outputs and logs, and 64 KiB
    in a code are allowed. `withdrawals`, `blobBaseFee`, a moved or replaced precompile, and another code for the four contracts that each block calls are refused.
  - Whether an address has storage and nothing else, so that no contract can be created there (EIP-7610), is asked of the state alone. Overrides of an account change nothing about it.
  - `eth_simulateV1` takes no notice of `traceTransfers`, as each transfer of ether has a log here anyway (EIP-7708), and its calls have no `maxUsedGas`.
  - With another `number` for its block, `eth_call` still gets only the hashes up to the block that it names from BLOCKHASH. It fails if the contract asks for a later one of the 256 before the other `number`. All further away are zero, as always.
  - Whoever subscribes to whole pending transactions misses some if more than 16 MiB of them came since its last turn, of which there are five a second.
  - A block whose receipts aren't kept is left out for whoever subscribed to logs or receipts, or has a filter for logs, without a word. `eth_getLogs` has an error then.
  - A hash or a block that nobody knows is `null` for `debug_getRawTransaction`, and an error for the other `debug_getRaw*`.
  - Not there: `eth_coinbase` (a follower has no address; open until four clients are compared), `debug_getBadBlocks` (none are kept, and an empty list would mislead),
    `eth_getBlockAccessList` and `debug_getRawBlockAccessList` (no EIP-7928 here), `eth_sign`, `eth_signTransaction` and `eth_sendTransaction` (the node has no accounts' keys),
    `testing_buildBlockV1` and `testing_commitBlockV1` (for test data only, and the second goes round the consensus), `trace_filter` and `eth_callMany`.
- **A question to `--http` can hold up a member's vote for a moment.** Calls and traces run on the thread that checks proposals. A proposal goes before all that wait, but not before the
  one that runs. A call gets at most 2^24 gas for its work, whatever it asks for. Of those tried, hashes of 4 KiB took longest, 0.26 s, and 120,000 small calls 0.03 s, without a trace.
  After each question the thread is free of them for four times as long as it took. A trace runs a whole block again, so a member refuses one that may take more than 30 million gas. A node without a key doesn't.
- **`peers` has one lock for its router.** RPCs are read and hashed, and long messages framed, outside of it. A vote
  still can't overtake a block that is already on its way on the same stream.
- **Whatever counts by address takes the first 64 bits of an IPv6 address for one.** So at most 8 nodes of one such network get in by calling, as behind one IPv4 address, also if they have a name here.
- **`n42` gives its state to others with `--give-state`.** It offers the last 256 final blocks at most, and only those that became final since its start. If it began with the state of others itself, it needs 256 blocks after that first, as whoever takes a state needs so many headers.
  An answer with the state has about 1 MiB, as it is made on the thread that checks proposals. A peer gets 32 MiB a second after the first 128 MiB, and all behind one address together get as much.
  All peers together get a fifth of that thread's time, and a refusal says after how long to ask again.
  With the state it also answers `commit_qc/1` and `bodies_by_range/2`, which other clients need for the headers. These have no such limit, like `bodies_by_range/1`, as other clients catch up with them; only a question for headers alone counts like one for the state. Each answer reads up to 4 MiB of blocks and one more. Peers that ask take turns by the time that their questions took, so an honest node gets the state more slowly while somebody keeps asking. One with a name here counts by its name, also when it comes again. A stranger, whom only `--open` lets in, begins anew with each connection, but all strangers together get at most a fifth of that time while one with a name asks.
  The first question about a block costs the most: a vote may wait 0.15 s for it with 100 million slots, and about 1 s with a billion. What was found is kept for one block, in 17 MiB or 166 MiB, so whoever asks about two in turn makes each question cost that. gov5 has taken a state from these pieces, a small one.
  `--give-state` belongs on a node without a key: `commit_qc/1` and `bodies_by_range/2` have no limit of their own, and are answered on the thread that also votes.
- **A node that began with `--import` relies on the committee for all before that.** It takes the state after a block from files that another client wrote, and what it can't check it names in its last line.
  It compares the root only after it wrote the state, so files with wrong contents can fill the disk before they are refused. Start with an empty folder again then.
  The body of the block after the state has to be among them. It holds the whole state in memory while it reads, which took 1.5 GiB for 7 million entries, however long `qmdb.bin` is. A member needs `--floor` for its first start there. If the others run, it waits for a commit above that. If all begin anew
  from the same files, or beside members that go on, under the conditions that the usage text of `n42` names, each has to say so with `--consensus.first-start-head`, or all wait for ever. The word is only taken while nothing has started in the folder. No program sees that the key started in another folder,
  or in a copy of this one, so it may be given only once for each key, and after a loss the member has to wait for the others. Nothing tells whether the other members
  really begin anew too, or hold the last commit: that is for the operators. They give up all views up to the floor first, which takes one time limit for each tenure.
  It has no blocks up to that one, and never ran those that led there. If its state is damaged later, it needs a new import. It doesn't notice a commit in conflict with its blocks if that comes late, as it may be of a block from before.
  A header may show the commit of a block more than 255 blocks before the state. Then this node waits until a header here, or its record, shows the commit of the block itself.
  JSON-RPC gives the error 4444 for `latest` until the first final block after the state.
- **A state that an earlier version kept is made again from the blocks.** So after `--keep` has removed the first ones, a folder of that version can't go on: a member needs an empty one, all blocks from a node that still has them, or an import, and a floor.
- **A node that began with `--take-state` relies on the committee for all before that.** For its start, a member's floor and `--consensus.first-start-head` the same holds as for `--import` above. Two members that take a state may get different blocks. So if all begin anew, compare the number and hash that each was told before the first start; an import from one bundle is the plainer way there. It checks that the state is the one under the root in a header with a commit, and never ran the blocks that led there.
  It has no blocks up to that one. If its state is damaged later, it has to be fetched again into a new folder. It doesn't notice a commit in conflict with its blocks if that comes late, as it may be of a block from before.
  A header may show the commit of a block more than 255 blocks before the state. Then this node waits until a header here, or its record, shows the commit of the block itself. It asks one question at a time, and all of the state has to come while the givers still offer it after the same block, which is for their next 256 blocks at most; else it begins again. So a large state never comes if the blocks are quick, and trying again doesn't help. At 208,000 entries a second, as measured on one machine, that is about 53 million with a block each second, and 426 million with one each 8 s (reckoned).
  A giver has 15 minutes for its headers and pages together, which is enough with 400 KiB in a second. Without a peer that gives a whole state, or with a wrong `--consensus.void-views`, it tries for ever, and says so. If it is cut off it can begin again in the same folder, but not in the short moment from the block after the state to the end: then it needs an empty one. The peer chooses after which block the state is, and it may be an old one: compare the block and view that are shown with those of others before a member starts there.
  JSON-RPC gives the error 4444 for `latest` until the first final block after the state. Others can't take a state from it first until it has 256 blocks or more of its own, as they need that many headers.
  What it has checked doesn't stay over a restart. The headers come with their whole blocks, up to 300 of them, as ra itself doesn't ask for `commit_qc/1`. It was tried over TCP with a small state of gov5's, and with 7.2 million slots between nodes of ra.
- **If all blocks run again, the state takes all its room again.** That is so after an upgrade that changes the form of the snapshot. The room of dead entries had been given back, and it comes back
  only at the second snapshot after the last start, so after up to 1000 blocks. Until then it takes about 160 bytes for each write of an account or a slot so far: with 105 million of them the folder grew from 5.9 to 16.2 GB.
  So look at the length of the files in `state` with `ls -l` before an upgrade, which is what they will take, and have that much room.
- **A member that catches up gives no votes for blocks.** It votes only for what it ran itself. So it counts as one of the t members that may fail.
- **`n42` and `follow` are for small states.** In memory are the hash of each contract code, and the place of each account and each storage slot, about 25 bytes for
  each, as measured with 700,000 of them. A start reads all of them from the disk, and a member doesn't vote until then: 7 seconds with these after 10 million writes, on a busy machine, and on another one 200 s with 201 million. If an entry turns out
  to be damaged later, the program ends and says which folder has to go. On disk each write of an account or a slot keeps 32 bytes for good. The 128 bytes of its entry go two snapshots after a later write, once the 31 beside it are dead too; so `ls` shows more than `du`. A start
  reads all blocks that are there. If a fault of this program made a wrong state, it stays in the snapshots after the
  fault is mended, so the folder has to go then.
- **One real power loss was seen,** which nine members on one computer came through, as `docs/NODE_DESIGN.md` tells. All others are of the simulated disk.
- **`member` can wait for ever for a block that nobody has.** A member that lost its record of votes signs nothing until it
  has the block of its lock, and a floor from its operator doesn't change that, as it may have helped to commit the block.
  If a quorum needs this member, the chain stands. Ruling 52 (i) gives the operator a word for a lost block, which isn't
  built yet.
- **After a quorum has lost its records, `n42` can't help to start the chain again.** A member without its record waits for a
  commit above its floor, also if its operator gave the floor, and nobody could make one then.
- **Nobody may put back a copy of a member's folder, or of a file in it.** An older record forgets votes, and the member
  could vote twice. Some such copies are noticed, but not all of them.
- **The pool of `n42` is in memory only.** A member that has just started leads with an empty one, so its blocks are empty until somebody sends it
  transactions. Gossip brings only new ones.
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
- **A wrong `--consensus.void-views` can't be mended in a folder.** The first start, `--import` or `--take-state` checks it, unless the head comes only later or
  lies below the folder's first block, and says so. All nodes have to have the same one: compare the line `void views`. `follow` doesn't know it.
- **A record of the first form (`n42reco1`) isn't taken, and none whose lock or last commit doesn't verify, or whose lock is older than its last vote to commit.** The member doesn't start then. The version that made it can go on with
  one that is sound. There is no way yet to take it over: a throwaway chain that needs the new version begins anew. Never move a record away, and never put an older one back.
  With a member that has stopped for good, keep its folder as it is and look for the cause.
  A record of the second form is taken over at the first start. After that there is no way back for the folder: an earlier version can't read the new form, and takes the record for a damaged one.
- **Once the archive has a block of more than 4 MiB as a file of its own, there is no way back for the folder.** An earlier version stops with `there is a file file-…` and changes nothing. Blocks that it wrote are taken as they are.
- **An answer with blocks is unpacked up to 64 MiB a block,** though the chain's gas allows about 1 MB. `n42` has at most 16 such questions open at
  once, so peers that answer falsely can fill 1 GiB, beside the 256 MiB of whole blocks that may wait.
- **A block whose transactions all depend on each other gains nothing from several threads.** With 2000 calls that write the same slot, one
  took about 4.3 microseconds on a busy computer, against about 2 for calls that don't meet. Each may run twice, so on a computer with few free cores such a block takes up to twice
  as long as one after the other. If `n42` may use only one processor, nothing runs twice; but it counts those that it may run on, not a container's quota.
- **`n42` ends if the computer's clock goes back by more than a second,** with 75, so a service starts it again. Its deadlines would be too far away. A start with the right time
  goes on. If it jumps forward, the member gives up its view once.
- **The same message can't go out twice by gossip within 30 s,** as the standard has it. A member that connects
  meanwhile doesn't get it, unless nobody at all was there to get it. `n42` gives Timeouts that it repeats to each peer directly. With a client that doesn't take those, the way out of a
  view can take about 30 s longer after a start.
- **A new name costs a stranger nothing.** `n42` limits what false messages cost by connection and by address. Many addresses at once
  could still slow a member down. A peer that is named in the command line isn't sent away
  for false messages, as it may only have passed them on, nor for a wrong block as an answer, after which it is asked last for a while. But it is shut out for a minute if it breaks the rules of GossipSub, or answers four times with a wrong report or certificate. Whoever shares
  the address of a member can take the 8 places for callers from there.
- **`n42` works best in a full mesh.** It passes on blocks, transactions and messages of others that it has checked. But one that lost its record asks only
  those that it is connected with, and needs a quorum of them.
- **`eth_el` is for test chains only.** It checks Ethereum's blocks from Frontier to Amsterdam, but not all that a public network needs:
  - Everything is in memory. Without `--folder` it is lost at the end. With it each start runs all blocks since the first one again, so a start takes longer with each block. Blocks and receipts are never dropped, and a sent transaction only when a final block has used its nonce. The state is kept after the first block and after the last 32 that ran. An older one is made again by running
    the blocks since the last kept one, each time that somebody asks, and the engine takes no block meanwhile. On a chain of 3,000 blocks that took 8 s.
  - With `--folder` it refuses a block of more than 8 MiB, as that doesn't fit into one record. Since Osaka no block may be longer, but before it one may.
  - The seal of a proof of work isn't checked, total difficulty isn't added up, a difficulty that rises by the number of the block isn't known, and the fork of the DAO is refused.
  - Before Byzantium the whole root is made again for each transaction, so long blocks of that time are slow.
  - Since EIP-161 an empty account from before goes when something touches it. RIPEMD-160's address goes only if the call isn't taken back, while mainnet has a case where it went all the same.
  - Its peers are the ones that it is told of. It gives them blocks, receipts and access lists, and takes only blocks. Both sides name their new transactions. AES runs in a time that depends on the key, so its connections aren't hardened for a public network.
  - `testing_*` is there on the port without a secret, so whoever reaches that port can change the chain.
- **`eth_cl` gives no block from before its last start.** If it starts again from its own final state while a peer is one final block behind, that peer may ask for an older one and not get it. Teku 26.12.1 then refuses this node for 12 hours, as read in its program. It never does so with a peer that its own settings name as a static one.
