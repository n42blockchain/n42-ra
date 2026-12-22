# Known limits

- **No proofs.** Every build is `--unproved`, so correctness rests on tests alone until M6.
- **Signing may leak through timing.** The source of `crypto` takes the same steps for every secret, but nothing checks
  the compiled code. Use throwaway test keys only.
- **Secret keys stay in memory.** Nothing wipes them after use.
- **The last commit can vanish silently if the disk damages it.** No later record says that it was durable. `Recovered`
  reports the bytes left out. Consensus must not assume that the log holds all that the journal of votes refers to.
- **A key is guarded by its folder.** The lock is on the folder and not on the key, so a copied or restored folder can
  sign twice. Never copy one, and never restore a backup of it.
- **A failed sync of a folder's names is trusted when the process starts again.** File systems with a journal stop
  after such a failure, but nothing here checks that.
- **Views from peers need a certificate before they reach the journal.** A vote at the highest possible view would block
  that kind of vote for good.
- **Links aren't encrypted.** The listener knows who dials, but whoever can change packets can change messages. Votes
  and proposals have signatures, so that can stop the chain, and not split it.
- **A member that is over 8192 blocks or 512 MiB behind can't catch up,** not even after a restart, and gives no votes
  for blocks while it tries. So it counts as one of the t members that may fail. M5 has to fetch from the bottom up.
- **Nothing removes old blocks from the disk yet.**
- **Evidence of double votes is incomplete.** Only the member that receives both votes can see them, it doesn't compare
  votes from a view before the voter's latest, and it only prints what it finds, once for each member.
- **No real power loss was tested.** Only the simulated disk has them.
