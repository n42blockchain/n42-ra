# Known limits

- **No proofs.** Every build is `--unproved`, so correctness rests on tests alone until M6.
- **Signing may leak through timing.** The source of `crypto` takes the same steps for every secret, but nothing checks
  the compiled code. Use throwaway test keys only.
- **Secret keys stay in memory.** Nothing wipes them after use.
- **No independent review yet.** `prim` and `crypto` are to be reviewed together with M2, before M3 relies on them.
