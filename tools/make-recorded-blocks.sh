#!/usr/bin/env bash
# make-recorded-blocks.sh BLOCKS.jsonl: writes the blocks for `follow` to the standard output, in the form that is
# described in crates/follow/src/read.rt. Each line of BLOCKS.jsonl is what a client gives for eth_getBlockByNumber
# with all transactions. n42-26 leaves the root of the registry out, which is taken as zero. If that is wrong, the
# block's hash shows it. Genesis is left out, as the genesis file has it. Rewards have to be in wei here, but ra shows them in gwei.
set -euo pipefail
[ $# = 1 ] || { echo "usage: $0 BLOCKS.jsonl" >&2; exit 2; }
exec jq -r '
    def hex: if . == null or . == "0x" then "-" else ltrimstr("0x") end;
    def list: if . == null or . == [] then "-" else join(",") end;
    def access: [(. // [])[] | (.address | hex) + ":" + ([.storageKeys[] | hex] | join("/"))] | list;
    def authorizations:
        [(. // [])[] | [.chainId, .address, .nonce, (.yParity // .v), .r, .s] | map(hex) | join(":")] | list;
    def transaction:
        (if .type == "0x0" then .v else .yParity // .v end) as $v
        | (if .type == "0x0" or .type == "0x1" then .gasPrice else .maxFeePerGas end) as $fee
        | ["tx"] + ([.hash, .type, .chainId // "0x0", .nonce, .maxPriorityFeePerGas // "0x0", $fee, .gas, .to, .value,
            .input] | map(hex)) + [(.accessList | access), (.authorizationList | authorizations)]
            + ([$v, .r, .s] | map(hex));
    select(.number != "0x0")
    | ["block"] + ([.hash, .parentHash, .miner, .stateRoot, .transactionsRoot, .receiptsRoot, .logsBloom, .number,
        .gasLimit, .gasUsed, .timestamp, .extraData, .baseFeePerGas, .withdrawalsRoot, .parentBeaconBlockRoot,
        .requestsHash,
        (.mobileRegistryRoot // ("0x" + "0" * 64))] | map(hex)),
      (.transactions[] | transaction),
      (.withdrawals[] | ["reward"] + ([.address, .amount] | map(hex)))
    | join(" ")' "$1"
