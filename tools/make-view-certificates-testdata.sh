#!/bin/bash
# make-view-certificates-testdata.sh N42_RS COMMIT: flattens the vectors of VIEW_CERT_V1 from n42-rs at a commit. Bytes are
# hexadecimal without a prefix, and `-` stands for nothing. Each line begins with its kind:
#   key KEY, of each member, the first one first       chain ID GENESIS_HASH
#   request NAME WIRE BODY  accept  or  refuse CHECK
#   answer NAME WIRE BODY   accept LEADS_TO  or  refuse CHECK  or  unavailable
#   choice ASKED_VIEW KIND:VIEW|- HELD...   which of the certificates that a member has goes out, each as KIND:VIEW
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
source=$(mktemp)
trap 'rm -f "$source"' EXIT
git -C "$1" show "$2:crates/n42/h2-wire/testdata/view_cert_vectors.json" > "$source"
sha256sum < "$source"
jq -r '
  def bare: if . then ltrimstr("0x") else "-" end;
  def held: "\(.cert_kind):\(.cert_view)";
  def bytes: "\(.key) \(.value.wire | bare) \(.value.body | bare)";
  (.pubkeys[] | "key " + bare), "chain \(.chain_id) \(.genesis_hash | bare)",
  (.requests | to_entries[] | "request \(bytes) " + (.value.result | if .accept then "accept" else "refuse \(.check)" end)),
  (.responses | to_entries[] | "answer \(bytes) " + (.value.result |
    if .unavailable then "unavailable" elif .verify then "accept \(.enter)" else "refuse \(.check)" end)),
  (.enter_ranking[] | "choice \(.request_view) \(.answer | if type == "object" then held else "-" end) " +
    ([.held[] | held] | join(" ")))' "$source" > view-certificates.txt
