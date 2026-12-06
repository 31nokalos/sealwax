#!/usr/bin/env bash
# Start a local gnodev node + gnoweb (http://127.0.0.1:8888) with the
# sealwax packages and realms loaded and the demo keys funded.
set -euo pipefail
cd "$(dirname "$0")/.."
. ./env.sh
DEPLOYER=$(gnokey list | awk '/ tavern /{print $6}')
ARGS=(-deploy-key "$DEPLOYER" -web-listener 127.0.0.1:${WEB_PORT:-8888} -node-rpc-listener 127.0.0.1:${RPC_PORT:-26657} -no-watch=false)
for k in tavern alice bob carol; do
  a=$(gnokey list | awk -v k=" $k " '$0 ~ k {print $6}')
  [ -n "$a" ] && ARGS+=(-add-account "$a=1000000000000ugnot")
done
exec gnodev local "${ARGS[@]}" "$@"
