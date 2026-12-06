// Package testattacker is a TEST-ONLY realm (never deployed) that plays a
// foreign realm which got hold of another realm's *sealwax.Round pointer.
package testattacker

import "gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1"

// TryCommit tries to commit into a round owned by another realm.
func TryCommit(cur realm, r *sealwax.Round, seal string) error {
	return r.Commit(0, cur, seal)
}

// TryReveal tries to reveal into a round owned by another realm.
func TryReveal(cur realm, r *sealwax.Round, value, salt string) error {
	_, err := r.Reveal(0, cur, value, salt)
	return err
}

// TryNewRound creates a round; it must belong to *this* realm.
func TryNewRound(cur realm, h int64) (*sealwax.Round, error) {
	return sealwax.NewRound(0, cur, "evil", sealwax.Config{CommitEnd: h + 5, RevealEnd: h + 10})
}
