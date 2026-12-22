# n42-ra

An experimental N42 node, written from scratch in [Rattle](https://github.com/anthropics/rattle).

> [!WARNING]
> This is research. It isn't audited, nothing in it is proved yet, and the language is a research preview itself.
> Never use it with real keys or real value. See [the known limits](docs/KNOWN_LIMITS.md).

The first goal is a chain of its own with 7 validators and HotStuff-2 consensus. [The plan](docs/PLAN.md) (in Chinese) has
the steps.

| Crate | Contents |
|---|---|
| `prim` | The canonical encoding |
| `crypto` | SHA-2 and Ed25519 |
| `store` | The log with its snapshots, and the journal of votes |
| `storm` | Crashes the store again and again, and checks that it keeps its promises |
| `bench` | Checks and times the optimized cryptography |
| `node` | A placeholder |

## Building

You need x86-64 Linux and a Rattle compiler built from source, in `../rattle` or where `RATTLE_SOURCE` says. Bazel isn't
needed.

```sh
./build.sh          # build
./build.sh test     # run the tests
./build.sh release  # build at O3
./ci.sh             # all of these, a short storm, and checks of the scripts' own guards
```

`storm.sh` writes to `/data2/n42-build/ra` unless `STORM_FOLDER` names another folder. The scripts stop while the folder
that `SLOT_LOCK` names exists, since we share a machine with benchmarks.

## License

Licensed under either of the [Apache License, Version 2.0](LICENSE-APACHE) or the [MIT license](LICENSE-MIT), at your
option. The test vectors in `testdata/` are the work of others, and [its README](testdata/README.md) has their terms.
