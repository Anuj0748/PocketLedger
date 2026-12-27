#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
xcrun swiftc App/Models.swift App/Ledger.swift App/Exchange.swift Tests/Checks.swift -o "$folder/checks"
"$folder/checks"
