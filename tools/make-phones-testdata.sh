#!/bin/bash
# make-phones-testdata.sh N42_RS COMMIT: turns gov5's requests and answers of `/mobileverify`, which n42-rs has too, into
# lines that crates/phones/src/tests.rt goes through from top to bottom.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
git -C "$1" archive "$2" crates/n42/mobileverify/testdata/gov5_cross_client_v1 | tar -x --strip-components=5 -C "$folder"
(cd "$folder" && sha256sum --quiet -c SHA256SUMS)
python3 -I - "$folder" > phones.txt <<'PYTHON'
import json, sys
read = lambda name: json.load(open(f"{sys.argv[1]}/{name}.json"))
pop, registry, receipt, cert = map(read, ["pop", "registry", "receipt", "cert"])
path = "/mobileverify/"
def ask(method, where, body, answer):
    text = answer["body"]
    assert text[-1] == "\n" and " " not in body and "\n" not in body
    print("ask", method, path + where, body or "-", answer["status"], text[:-1])
def registration(phone):
    return json.dumps({"pop": phone["pop"], "pubkey": phone["pubkey"]}, separators=(",", ":"))
phones = {phone["device"]: phone for phone in pop["devices"]}

for one in pop["rejections"]:
    is_get = one["case"].startswith("GET")
    ask("GET" if is_get else "POST", "register", "" if is_get else one.get("request_body") or registration(one), one)
print("new")
ask("GET", "health", "", registry["empty"]["health"])
def let_in(step):
    for one in step["registrations"]:
        for answer in ["register", "register_again_while_pending"]:
            ask("POST", "register", registration(phones[one["device"]]), one[answer])
    ask("GET", "health", "", step["health_before_commit"])
    print("commit", step["commit_last_seen_ms"], step["root"], step["export_committed"])
    for one in step["register_after_commit"]:
        ask("POST", "register", registration(phones[one["device"]]), one["register"])
    ask("GET", "health", "", step["health_after_commit"])
steps = registry["steps"]
let_in(steps[0])
let_in(steps[1])
print("block", cert["block_hash"], cert["block_number"])
closed = cert["cohort_coordinator_response"]
closing_ms = json.loads(closed["body"])[0]["windowClosedAt"]
for one in receipt["server_outcomes"]:
    if "after the chain reached N+1" in one["case"]:
        print("height", cert["block_number"] + 1, closing_ms)
    is_get = one["case"].startswith("GET")
    ask("GET" if is_get else "POST", "receipt", one.get("request_body", ""), one)

# All four phones, one of which found another root.
print("new")
for step in steps:
    let_in(step)
print("block", cert["block_hash"], cert["block_number"])
ask("GET", "cert/" + cert["block_hash"], "", cert["no_cert_response"])
said = [(one["index"], one["device"], cert["majority_root"], one["signature"]) for one in cert["signer_signatures"]]
said.append((1, 2, cert["minority_root"], cert["minority_bucket"]["aggregate_signature"]))
for index, device, root, signature in said:
    body = {"blockHash": cert["block_hash"], "blockNumber": cert["block_number"], "pubkey": phones[device]["pubkey"],
            "receiptsRoot": root, "signature": signature, "timestampMs": closing_ms}
    ask("POST", "receipt", json.dumps(body, separators=(",", ":")), {"status": 200, "body": f'{{"index":{index}}}\n'})
print("height", cert["block_number"] + 1, closing_ms)
ask("GET", "cert/0x" + cert["block_hash"], "", closed)
for one in read("mask")["valid"]:
    print(" ".join(["mask", one["mask"]] + [str(index) for index in one["indices"]]))
PYTHON
