#!/usr/bin/env bash
# Compute a sealwax/v1 commitment locally.
# usage: scripts/seal.sh <roundID> <address> <value> [salt]
# Prints "salt seal". If no salt is given a random one is generated.
set -euo pipefail
[ $# -ge 3 ] || { echo "usage: $0 <roundID> <address> <value> [salt]" >&2; exit 2; }
ROUND=$1; ADDR=$2; VALUE=$3; SALT=${4:-$(openssl rand -hex 16)}
LEN=$(printf '%s' "$VALUE" | wc -c | tr -d ' ')
SEAL=$(printf '%s' "sealwax/v1|$ROUND|$ADDR|$LEN|$VALUE|$SALT" | shasum -a 256 | cut -d' ' -f1)
echo "$SALT $SEAL"
