# Meeting other clients

How ra meets a member of another client on a throwaway chain, and what has been shown. The plan that led here is in git.

## Terms

- A throwaway chain made for this, with its own chain id, genesis and keys, on one machine. Never a node of a run in progress,
  and never chain 94. Each run needs the word of those who run the other clients.
- The chain has transactions, contract calls, and at least one request of each of the contracts at 7002 and 7251.
  Otherwise equal roots say little.
- Every gov5 validator needs `--consensus.vote-floor 0` at its very first start, and never again after that. If the chain
  has to begin again with new folders, it takes a new genesis file, even if it never made a block: its keys have signed
  Timeouts.
- A gov5 node sends those away that are above its limit of peers and not on its list. So a disconnect is no failure: ra
  dials again after a growing pause, and counts it.

## It stops at once, ra first, if

- a root, a hash or a certificate differs. Both sides' bytes are kept, and nobody guesses who is right.
- two blocks are final at one height, or one view has two certificates.
- another client refuses a block or a message of ra, or ra one of theirs.
- ra's memory passes 2 GiB, or another member's grows because of ra.
- a member ends by itself, or the chain stands still for longer than the turns of the leaders that are away.

## The steps, on 2026-12-23

| | What | Result |
| --- | --- | --- |
| 1 to 3 | `visit greet`, `stranger` and `fetch` with one gov5 node: greeting, another genesis, and blocks by hash and by range | Passed |
| 4 | `visit listen`: every message of consensus decodes, and every certificate verifies | Passed after a mend: ra had put the chain in front of its messages, where the others have them bare. 15 minutes, 57 turns of leaders, without a Timeout or a NewView, as no view was lost |
| 5 | `follow`: 30 minutes, 10 minutes away, then the rest | Passed: 2,960 blocks, every result the same. An hour was planned |
| 6 | 5 gov5 and 2 ra make blocks for 33 minutes. Away for 2 minutes each: one gov5, two gov5, one ra, both ra | Passed: 938 blocks with 3,016 transactions, the same at all. ra led 256 of them |
| 7 | 2 gov5, 2 n42-rs, 2 n42-26 and 1 ra make blocks for 33 minutes. Away for 2 minutes each: both of one client, for each of the three, and ra | Passed, with few transactions: 925 blocks, the same at all. ra led 128 of them and signed 869 of 924 certificates. Only 166 transactions, 44 of them in blocks of ra, as the load ended with the first absence |

## Not shown

- A steady load with all four clients, a block near the gas limit, or a request for a deposit, which a chain of this profile can't have.
- `follow --strict` ends at the first thing that is wrong, but only a wrong body and the limit of memory have a test. It says nothing of a wrong decision
  for a view that is final already.
- Strangers, an attack, more than one machine, or a longer run with several clients.
- That another client takes a NewView of ra: no log says so. ra has led blocks right after lost views, and gov5 certified them.
- Which votes ra withheld, and whether a block came in time or was asked for: its log doesn't tell.
