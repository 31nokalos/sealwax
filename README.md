# Sealwax 🕯️ — wax-sealed envelopes for Gno

**Sealwax is a reusable commit–reveal engine for Gno realms.** Import one package and your realm gets
sealed bids, secret ballots, rock-paper-scissors or provably fair multi-party randomness — with the
tricky parts (seal format, binding to the caller, deadlines, limits, cross-realm safety) done once and tested.

On a public chain the last mover always wins: whoever acts last can read everyone else's choice from the
chain and react to it. Commit–reveal fixes that. Everyone first publishes a hash of their choice (the
*seal*); when the deadline passes, everyone opens their seal and the realm checks it. Simple to describe,
easy to get subtly wrong. Sealwax packages it as a building block.

| | Path (Onyx testnet, `onyx-1`) | What it is |
|---|---|---|
| 📦 **sealwax** | `gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1` | The commit–reveal engine: `Round`, seal format, `Seed`/`Draw`/`Shuffle` |
| 📦 **sealview** | `gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealview/v1` | gnoweb rendering helpers: phase timeline, countdown, participant table, seal calculator |
| 🕯️ **auction** | `gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/auction` | Deposit-backed sealed-bid **Vickrey** auction with real `ugnot` deposits and pull refunds |
| 🗳️ **ballot** | `gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/ballot` | Sealed polls: no running tally, no bandwagon, re-seal until the deadline |
| 🎲 **dice** | `gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/dice` | Fair dice table: every player contributes entropy, nobody controls the roll |

> 🎬 **Demo video (2:13):** https://sealwax-demo.zuhause-server.workers.dev
>
> **Live on the Onyx testnet (onyx-1)** since 6 Dec 2026, deployed with gnokey v1.8.1:
> [auction](https://onyx.testnets.gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/auction) ·
> [ballot](https://onyx.testnets.gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/ballot) (with an open judges' poll) ·
> [dice](https://onyx.testnets.gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/dice) ·
> [sealwax package](https://onyx.testnets.gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1) ·
> [sealview package](https://onyx.testnets.gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealview/v1).

---

## Use it in your realm (20 lines)

A sealed rock-paper-scissors match:

```go
package rps

import (
	"chain/runtime"

	"gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1"
)

var round *sealwax.Round // keep it unexported

func init(cur realm) {
	h := runtime.ChainHeight()
	var err error
	round, err = sealwax.NewRound(0, cur, "match-1", sealwax.Config{
		CommitEnd:  h + 300, // ~20 min to seal a move
		RevealEnd:  h + 600, // ~20 min to open it
		MaxEntries: 2,
	})
	if err != nil {
		panic(err)
	}
}

// Play seals a move: seal = sha256("sealwax/v1|<round>|<you>|<len>|<move>|<salt>").
func Play(cur realm, seal string) {
	if err := round.Commit(0, cur, seal); err != nil {
		panic(err)
	}
}

// Open reveals the move. Validate the meaning first; the package checks the seal.
func Open(cur realm, move, salt string) {
	if move != "rock" && move != "paper" && move != "scissors" {
		panic("invalid move")
	}
	if _, err := round.Reveal(0, cur, move, salt); err != nil {
		panic(err)
	}
}
```

Once `round.IsClosed()`, read `round.Opened()` (copies, in commit order) and decide the winner.
Unopened seals are in `round.Sealed()`.

## API

```go
// Creating — rlm is your realm's `cur` (grc20-style `_ int, rlm realm` convention).
func NewRound(_ int, rlm realm, localID string, cfg Config) (*Round, error)

type Config struct {
	CommitEnd, RevealEnd int64 // absolute block heights
	MaxEntries           int   // default 128, hard cap 1000
	MaxValueLen          int   // default 128 bytes, hard cap 4096
	AllowRecommit        bool  // let committers replace their seal while sealing is open
}

// Mutating — the participant is always rlm.Previous().Address(), i.e. whoever called your realm.
func (r *Round) Commit(_ int, rlm realm, seal string) error
func (r *Round) Reveal(_ int, rlm realm, value, salt string) (Entry, error)

// Reading — all return copies.
func (r *Round) ID() string                  // "<realm pkgpath>:<localID>", bound into every seal
func (r *Round) Phase() Phase                // PhaseCommit | PhaseReveal | PhaseClosed
func (r *Round) PhaseAt(h int64) Phase
func (r *Round) IsClosed() bool
func (r *Round) BlocksLeft() int64
func (r *Round) Size() int; RevealedCount() int; Has(address) bool
func (r *Round) Entry(address) (Entry, bool)
func (r *Round) Entries() []Entry            // commit order
func (r *Round) Opened() []Entry; Sealed() []Entry
func (r *Round) Complete() bool              // every seal opened (use it to void randomness on selective abort)
func (r *Round) Seed() ([]byte, error)       // 32-byte shared randomness once closed

// Pure helpers.
func Commitment(roundID string, who address, value, salt string) string
func Verify(roundID string, who address, value, salt, seal string) bool
func Preimage(roundID string, who address, value, salt string) string
func ValidSalt(salt string) bool
func Draw(seed []byte, label string, n int) int       // unbiased integer in [0, n)
func Shuffle(seed []byte, label string, n int) []int  // uniform permutation
```

Phases are a pure function of block height — no keeper transaction is needed to "close" a round, and
nobody (not even the realm that created it) can move a deadline:

```
height < CommitEnd               commit   seals accepted
CommitEnd <= height < RevealEnd  reveal   openings accepted (ends early once every seal is open)
height >= RevealEnd              closed   final
```

## The seal

```
seal = lowercase hex( sha256( "sealwax/v1|" + roundID + "|" + address + "|" + len(value) + "|" + value + "|" + salt ) )
```

* **Round ID** (`gno.land/r/.../auction:3`) — an opening can't be replayed in another round or realm.
* **Address** — copy-cat protection: Mallory can copy Alice's seal, but can't open it as herself.
* **Length prefix** — the encoding is injective for arbitrary values (values may contain `|`).
* **Salt** — 16–128 chars of `[0-9A-Za-z_-]`. Without it, small value spaces (yes/no, 1–8) could be brute-forced from the hash.

Compute it **locally** — your value never leaves your machine:

```sh
scripts/seal.sh 'gno.land/r/demo/x:1' g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5 'hello|world' 0123456789abcdef
# 0123456789abcdef 25613d1ede81233863d12574b914ec405eeb6bfc78773ca2ae6cd122255cfce9
```

The same test vector is asserted in `p/sealwax/sealwax_test.gno`. Each demo realm also offers an on-page
seal calculator for convenience; it is clearly labelled, because the gnoweb server you browse sees what
you type.

## The demo realms

**🕯️ Sealed-bid auction** (`r/.../sealwax/auction`) — a real-money use of the package.
`Create` lists an item with a reserve price; `Bid` takes a seal **plus a `ugnot` deposit** (≥ your bid —
deposits are public, so over-collateralize to hide your bid); `Reveal` opens it; `Settle` (anyone) picks the
highest opened bid ≥ reserve, ties to the earliest seal, and charges the **second-highest** bid (Vickrey),
so bidding your true value is the best strategy; `Claim` withdraws refunds and proceeds (pull payments).
Seals never opened **burn** their deposit (it stays locked in the realm, owed to nobody). Paying it to the
seller would make shill bidding free; burning makes every unopened shill bid cost its full deposit (see
`TestShillLadderIsCostly`). Deposits have a 0.1 GNOT floor so filling all 100 seats is expensive.
The home page shows a live **solvency line** (realm balance vs. locked deposits + claimable credits).

**🗳️ Sealed ballot** (`r/.../sealwax/ballot`) — 2–8 options, an optional voter allowlist, voters can
re-seal (change their mind) until sealing closes; the page tallies only when the poll closes and then shows
bars, turnout and ties.

**🎲 Fair dice** (`r/.../sealwax/dice`) — players seal "lucky words" + salt; once **all** are opened,
`Seed()` mixes every secret and each player's dice are `Draw(seed, "die1/<addr>", 6)+1`. If anyone stays
silent the table is **void** and the quitter is named: a quitter can veto a roll in public but never pick
one (otherwise whoever holds k seats could choose among 2^k − 1 outcomes). Optional invite list. The page
shows the seed, how to recompute every roll and a fair seating order from `Shuffle`.

Every page renders the phase timeline, a block countdown with an estimated time, a participants table,
gnoweb `exec` forms for every action and a "verify it yourself" section.

## Security notes

An independent adversarial review (fresh reviewer, code only) confirmed the seal encoding, binding, phase
logic, realm handling and solvency accounting, and found five design issues that are now fixed and covered
by tests: free shill bidding via forfeits paid to the seller, seat filling, sybil steering of the dice via
selective reveals, the ballot event leaking the option, and coins stuck when sent to non-deposit functions.

* **Identity comes from the call frame, never from arguments.** The committer is `rlm.Previous().Address()`
  and `rlm.IsCurrent()` is checked, so a realm can't accidentally let users act in someone else's name.
* **Home-realm guard.** A `Round` only accepts mutations whose realm token is the realm that created it
  (sub-realm suffix stripped, as in grc20). Even if a realm leaks its `*Round`, a foreign realm can't
  commit or reveal into it — proven by `p/sealwax/filetests/foreign_realm_filetest.gno` with a real
  attacker realm.
* **No interior pointers escape.** All getters return value copies; internal trees are unexported.
* **Payments:** `Bid` reads `unsafe.OriginSend()` only after `cur.Previous().IsUserCall()` (so a
  `maketx run` script or intermediate realm can't present a phantom payment — verified on a live node),
  accepts exactly one coin of `ugnot`, records the deposit only after the seal is accepted, and pays out
  only through `Claim` (state cleared before `SendCoins`). Liabilities are tracked and asserted in tests.
  Every other entry point refuses attached coins, so nothing can get stuck in a realm by accident.
* **Nobody profits from silence.** Forfeited auction deposits are burned, not paid to the seller (who
  could otherwise shill for free and would have a reason to censor reveals); incomplete dice tables are
  void instead of rolling with the remaining secrets.
* **DoS limits:** entries per round (auction 100, ballot 500, dice 32, package max 1000), value length,
  title/option lengths, phase lengths (≤ 200 000 blocks), paginated listings. Seats are first come, first
  served, so realms gate entry: deposit floor (auction), allowlists (ballot voters, private dice tables),
  plus the chain's own storage deposit for every seal.
* **Render escaping:** all user strings go through `p/nt/markdown/sanitize` (`InlineText`/`TableCell`);
  form attribute values are only ever numbers or validated hex.

Known limitations (inherent to commit–reveal, documented rather than hidden):

* Reveals are public. Sealing hides choices **until the reveal phase**; it is not an anonymous ballot.
* Selective abort: a late revealer can see the outcome and stay silent. The package exposes `Complete()`
  so realms can void incomplete rounds (dice) or attach burnable deposits (auction); it cannot be fixed
  inside commit–reveal itself.
* Open seats can be taken by anyone; on open polls/tables a spammer can take seats (and on dice, void a
  table) at the cost of fees and storage deposits. Auction seats need a refundable 0.1 GNOT deposit, so
  squatting all 100 costs 10 GNOT of capital plus gas/storage. Use the allowlists for anything that matters.
* A dice quitter can veto a roll after seeing it: when re-running a void table, drop the named quitters
  from the invite list. Callers of `dice.Result` must check `Outcome.Void`.
* Deposit sizes are public and bound bids from above; a seller can shill-bid from a second address
  (standard Vickrey caveat). One address = one voice; Sybil resistance is out of scope.
* Countdown times are estimates (≈ 4 s/block on Onyx); deadlines are exact block heights.

## Development

```sh
. ./env.sh                       # Go 1.25.9 + gno/gnokey/gnodev built from tag chain/onyx (5cdbc25)
gno test ./p/... ./r/...         # 41 unit tests + 1 attacker-realm filetest
gno lint ./p/... ./r/...
scripts/dev.sh                   # gnodev + gnoweb on http://127.0.0.1:8888 with funded demo keys
scripts/call.sh alice ballot Vote 1 <seal>   # local transactions
scripts/deploy.sh                # deploy everything to Onyx (needs ~15 GNOT on the `tavern` key)
```

Layout: `p/sealwax` (engine + tests + filetests), `p/sealview` (rendering), `r/{auction,ballot,dice}`
(demo realms + tests), `tests/attacker` (test-only hostile realm, never deployed), `scripts/`, `video/`.

## License

Apache-2.0 — see [LICENSE](LICENSE).
