# Rattle issues met by n42-ra

Compiler: `build/rattle`, sha256 f33002fb…, from commit 3237c14.

1. **Unproved plain Rattle has no run-time checks.** Without `#![dialect(Rust)]`, `let v: Vec<u32> = vec![1, 2, 3]; v[7]`
   returns 0 with exit status 0, and `254u8 + 2` gives 0. This is documented, not a bug. `build.sh` requires the dialect.
2. **`test-list` fails on a crate with no tests** (`error: NAME has no tests`). `build.sh` skips such crates.
3. **The official `run_tests.sh` runs each test under `timeout`, which makes its own process group.** Killing the caller's
   group leaves the test running, so `build.sh` kills by session.
