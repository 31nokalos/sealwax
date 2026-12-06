#!/usr/bin/env bash
# Deploy sealwax + sealview + the three demo realms with one command.
#
#   scripts/deploy.sh                 # Onyx testnet (onyx-1)
#   REMOTE=127.0.0.1:26657 CHAIN_ID=dev scripts/deploy.sh   # local gnodev
#
# Needs: the `tavern` key in .gnohome (address = namespace) funded with
# ~15 GNOT (≈12 GNOT storage deposit at 100 ugnot/byte + ≈1.3 GNOT fees).
set -euo pipefail
cd "$(dirname "$0")/.."
. ./env.sh
KEY=${KEY:-tavern}
REMOTE=${REMOTE:-$GNO_REMOTE}
CHAIN_ID=${CHAIN_ID:-$GNO_CHAIN_ID}
NS=$(gnokey list | awk -v k=" $KEY " '$0 ~ k {print $6}')
[ -n "$NS" ] || { echo "key $KEY not found in $GNOHOME" >&2; exit 1; }
[ "$NS" = "g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60" ] || { echo "namespace in sources is g1d26su85...; key $KEY is $NS" >&2; exit 1; }

echo "deployer $NS -> $REMOTE ($CHAIN_ID)"
gnokey query bank/balances/$NS -remote "$REMOTE" | tail -1

PKGS=(
  "p/sealwax:gno.land/p/$NS/sealwax/v1"
  "p/sealview:gno.land/p/$NS/sealview/v1"
  "r/ballot:gno.land/r/$NS/sealwax/ballot"
  "r/auction:gno.land/r/$NS/sealwax/auction"
  "r/dice:gno.land/r/$NS/sealwax/dice"
)
for entry in "${PKGS[@]}"; do
  dir=${entry%%:*}; path=${entry#*:}
  if gnokey query vm/qfile -data "$path" -remote "$REMOTE" >/dev/null 2>&1; then
    echo "= $path already deployed, skipping"; continue
  fi
  echo "+ $path"
  # Stage a copy without the filetests/ folder (test-only helpers).
  stage=$(mktemp -d); cp "$dir"/*.gno "$dir"/gnomod.toml "$stage"/
  ok=""
  for attempt in 1 2 3; do
    if out=$(cat .gnohome/password | gnokey maketx addpkg -insecure-password-stdin \
      -pkgdir "$stage" -pkgpath "$path" \
      -gas-fee ${GAS_FEE:-250000ugnot} -gas-wanted ${GAS_WANTED:-120000000} -max-deposit ${MAX_DEPOSIT:-20000000ugnot} \
      -broadcast -chainid "$CHAIN_ID" -remote "$REMOTE" "$KEY" 2>&1); then
      echo "$out" | grep -E "GAS USED|STORAGE|HEIGHT|TX HASH"; ok=1; break
    fi
    echo "$out" | grep -m1 -E "Data:|signature" >&2 || true
    echo "  attempt $attempt failed, retrying after the next block..." >&2; sleep 6
  done
  rm -rf "$stage"
  [ -n "$ok" ] || { echo "deploy of $path failed" >&2; exit 1; }
  sleep ${BLOCK_WAIT:-3}  # let the sequence number advance
done
echo "done."
