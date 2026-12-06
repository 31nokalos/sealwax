# Source me: . ./env.sh
export GT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")" && pwd)"
export GOROOT="$GT_ROOT/toolchain/go"
export GOPATH="$GT_ROOT/toolchain/gopath"
export GOCACHE="$GT_ROOT/toolchain/gocache"
export GOMODCACHE="$GOPATH/pkg/mod"
export GOTOOLCHAIN=local
export GNOROOT="$GT_ROOT/toolchain/gno-src"
export GNOHOME="$GT_ROOT/.gnohome"
export PATH="$GT_ROOT/toolchain/bin-v181:$GT_ROOT/toolchain/bin:$GOROOT/bin:$GOPATH/bin:$PATH"
export GNO_CHAIN_ID="onyx-1"
export GNO_REMOTE="https://rpc.onyx.testnets.gno.land:443"
