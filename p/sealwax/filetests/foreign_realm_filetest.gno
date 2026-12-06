// PKGPATH: gno.land/r/test/victim

// A realm that (mistakenly) leaks its *Round to a foreign realm must still be
// safe: the round only accepts calls whose realm token is its home realm.
package victim

import (
	"chain/runtime"
	"strings"

	"gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1"
	attacker "gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/testattacker"
)

var round *sealwax.Round

func init(cur realm) {
	h := runtime.ChainHeight()
	var err error
	round, err = sealwax.NewRound(0, cur, "1", sealwax.Config{CommitEnd: h + 10, RevealEnd: h + 20})
	if err != nil {
		panic(err)
	}
}

func main(cur realm) {
	seal := strings.Repeat("a", 64)
	println(attacker.TryCommit(cross(cur), round, seal))
	println(attacker.TryReveal(cross(cur), round, "x", "0123456789abcdef"))
	println(round.Size())

	// The home realm itself works, and the committer is whoever called it.
	if err := round.Commit(0, cur, seal); err != nil {
		panic(err)
	}
	println(round.Size(), round.HomeRealm())

	// A round created by the attacker belongs to the attacker, not to us.
	evil, err := attacker.TryNewRound(cross(cur), runtime.ChainHeight())
	println(err, evil.HomeRealm())
	println(evil.Commit(0, cur, seal))
}

// Output:
// sealwax: round belongs to another realm
// sealwax: round belongs to another realm
// 0
// 1 gno.land/r/test/victim
// undefined gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/testattacker
// sealwax: round belongs to another realm
