#!/usr/bin/env bash
# Thin wrapper around `gnokey maketx call` using the project's key store.
# usage: [SEND=1000ugnot] [REMOTE=..] [CHAIN_ID=..] scripts/call.sh <key> <realm-suffix> <func> [args...]
#   realm-suffix: auction | ballot | dice  (under gno.land/r/<ns>/sealwax/)
set -euo pipefail
cd "$(dirname "$0")/.."
. ./env.sh
KEY=$1; REALM=$2; FUNC=$3; shift 3
NS=${NS:-g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60}
REMOTE=${REMOTE:-127.0.0.1:26657}
CHAIN_ID=${CHAIN_ID:-dev}
ARGS=()
for a in "$@"; do ARGS+=(-args "$a"); done
SENDARG=()
[ -n "${SEND:-}" ] && SENDARG=(-send "$SEND")
cat .gnohome/password | gnokey maketx call -insecure-password-stdin \
  -pkgpath "gno.land/r/$NS/sealwax/$REALM" -func "$FUNC" ${ARGS[@]+"${ARGS[@]}"} ${SENDARG[@]+"${SENDARG[@]}"} \
  -gas-fee ${GAS_FEE:-100000ugnot} -gas-wanted ${GAS_WANTED:-50000000} \
  -broadcast -chainid "$CHAIN_ID" -remote "$REMOTE" "$KEY"
