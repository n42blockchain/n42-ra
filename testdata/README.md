# Test vectors

`tools/make-testdata.sh` writes all of these files.

| File | From | Terms |
|---|---|---|
| `ed25519-sign.txt` | `crypto/ed25519/testdata/sign.input.gz` of Go 1.26 (128 signatures; the original is by the authors of Ed25519) | Go's BSD-3-Clause license, as in `LICENSE-CURVE25519-VOI`, which names the Go Authors too |
| `ed25519-wycheproof.txt` | `eddsa_test.json.gz` of curve25519-voi 2ab5a27a1729, which is Project Wycheproof 0.8rc16 | Wycheproof's Apache-2.0 license, whose text is in `../LICENSE-APACHE` |
| `ed25519-edge.txt` | `ed25519vectors.json.gz` of the same, from C2SP's ed25519vectors. The verdicts are ours, from its flags and our rule | `LICENSE-CURVE25519-VOI` (BSD-3-Clause) |
| `sha2.txt` | GNU coreutils' digests of random messages | None |

The expected verdict of an edge case is refusal if it has the flag `LowOrderA`, `LowOrderResidue`, `NonCanonicalA`
or `NonCanonicalR`. A small-order R alone is allowed.
