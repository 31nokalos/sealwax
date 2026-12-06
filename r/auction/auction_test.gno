package auction

import (
	"chain"
	"chain/banker"
	"strconv"
	"strings"
	"testing"

	"gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

var (
	seller = testutils.TestAddress("seller")
	alice  = testutils.TestAddress("alice")
	bob    = testutils.TestAddress("bob")
	carol  = testutils.TestAddress("carol")
	dave   = testutils.TestAddress("dave")

	realmAddr = chain.PackageAddress("gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/auction")
)

const (
	saltA = "aaaaaaaaaaaaaaaa"
	saltB = "bbbbbbbbbbbbbbbb"
	saltC = "cccccccccccccccc"
	saltD = "dddddddddddddddd"
)

func sealBid(id int, who address, bid int64, salt string) string {
	return sealwax.Commitment(RoundID(id), who, strconv.FormatInt(bid, 10), salt)
}

// deposit simulates `-send`: the coins land at the realm and OriginSend
// describes them. The caller must have called testing.SetRealm(user).
func deposit(amount int64) {
	coins := chain.Coins{{Denom: Denom, Amount: amount}}
	testing.IssueCoins(realmAddr, coins)
	testing.SetOriginSend(coins)
}

func balance(a address) int64 { return banker.NewReadonlyBanker().GetCoin(a, Denom) }

// The test harness resets bank balances between test functions while realm
// state persists, so solvency is checked relative to the start of each test:
// every ugnot that entered the realm during the test must still be covered.
func solvencyBase() int64 {
	locked, claimable := Liabilities()
	return locked + claimable - balance(realmAddr)
}

func checkSolvency(t *testing.T, base int64) {
	t.Helper()
	locked, claimable := Liabilities()
	urequire.True(t, balance(realmAddr)+base >= locked+claimable,
		"insolvent: balance "+strconv.FormatInt(balance(realmAddr), 10)+" + "+strconv.FormatInt(base, 10)+" < "+strconv.FormatInt(locked+claimable, 10))
}

func TestVickreyAuction(cur realm, t *testing.T) {
	base := solvencyBase()
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Last cask of Dragonfire Ale", "Aged 300 years", 1_000_000, 1_000_000, 10, 10)

	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(5_000_000)
	Bid(cross(cur), id, sealBid(id, alice, 3_000_000, saltA))
	testing.SetRealm(testing.NewUserRealm(bob))
	deposit(2_000_000)
	Bid(cross(cur), id, sealBid(id, bob, 2_000_000, saltB))
	testing.SetRealm(testing.NewUserRealm(carol))
	deposit(4_000_000)
	Bid(cross(cur), id, sealBid(id, carol, 4_000_000, saltC))
	testing.SetRealm(testing.NewUserRealm(dave))
	deposit(1_500_000)
	Bid(cross(cur), id, sealBid(id, dave, 2_000_000, saltD)) // bid above deposit
	checkSolvency(t, base)
	locked, _ := Liabilities()
	uassert.Equal(t, int64(12_500_000), locked)

	// Duplicate bid rejected.
	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(1_000_000)
	uassert.AbortsWithMessage(t, cur, sealwax.ErrAlreadyCommitted.Error(), func() { Bid(cross(cur), id, sealBid(id, alice, 1, saltA)) })

	page := Render(strconv.Itoa(id))
	uassert.True(t, strings.Contains(page, "Place a sealed bid"), page)
	uassert.False(t, strings.Contains(page, "3 GNOT"), "bids must stay hidden while sealed")

	testing.SkipHeights(10)
	testing.SetRealm(testing.NewUserRealm(alice))
	Reveal(cross(cur), id, 3_000_000, saltA)
	testing.SetRealm(testing.NewUserRealm(bob))
	Reveal(cross(cur), id, 2_000_000, saltB)
	testing.SetRealm(testing.NewUserRealm(dave))
	uassert.AbortsContains(t, cur, "exceeds your deposit", func() { Reveal(cross(cur), id, 2_000_000, saltD) })
	// Carol stays silent. Settling too early fails.
	uassert.AbortsWithMessage(t, cur, sealwax.ErrNotClosed.Error(), func() { Settle(cross(cur), id) })

	testing.SkipHeights(10)
	testing.SetRealm(testing.NewUserRealm(bob)) // anyone can settle
	Settle(cross(cur), id)
	uassert.AbortsWithMessage(t, cur, "already settled", func() { Settle(cross(cur), id) })

	uassert.Equal(t, int64(3_000_000), ClaimableOf(alice)) // 5M deposit - 2M price
	uassert.Equal(t, int64(2_000_000), ClaimableOf(bob))
	uassert.Equal(t, int64(0), ClaimableOf(carol))
	uassert.Equal(t, int64(0), ClaimableOf(dave))
	uassert.Equal(t, int64(7_500_000), ClaimableOf(seller)) // 2M price + 4M + 1.5M forfeited
	locked, claimable := Liabilities()
	uassert.Equal(t, int64(0), locked)
	uassert.Equal(t, int64(12_500_000), claimable)
	checkSolvency(t, base)

	page = Render(strconv.Itoa(id))
	uassert.True(t, strings.Contains(page, "Sold to"), page)
	uassert.True(t, strings.Contains(page, "pays **2 GNOT**"), page)
	uassert.True(t, strings.Contains(page, "forfeited 4 GNOT"), page)

	// Pull payments.
	before := balance(alice)
	testing.SetRealm(testing.NewUserRealm(alice))
	Claim(cross(cur))
	uassert.Equal(t, before+3_000_000, balance(alice))
	uassert.Equal(t, int64(0), ClaimableOf(alice))
	uassert.AbortsWithMessage(t, cur, "nothing to claim", func() { Claim(cross(cur)) })
	testing.SetRealm(testing.NewUserRealm(seller))
	Claim(cross(cur))
	testing.SetRealm(testing.NewUserRealm(bob))
	Claim(cross(cur))
	checkSolvency(t, base)
	_, claimable = Liabilities()
	uassert.Equal(t, int64(0), claimable)
}

func TestTieGoesToEarliestSeal(cur realm, t *testing.T) {
	base := solvencyBase()
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Tie", "", 0, 1, 5, 5)
	testing.SetRealm(testing.NewUserRealm(bob))
	deposit(700)
	Bid(cross(cur), id, sealBid(id, bob, 500, saltB))
	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(500)
	Bid(cross(cur), id, sealBid(id, alice, 500, saltA))
	testing.SkipHeights(5)
	testing.SetRealm(testing.NewUserRealm(alice))
	Reveal(cross(cur), id, 500, saltA)
	testing.SetRealm(testing.NewUserRealm(bob))
	Reveal(cross(cur), id, 500, saltB)
	// All revealed: closed early, no need to wait.
	Settle(cross(cur), id)
	a := mustAuction(id)
	uassert.Equal(t, bob, a.winner)
	uassert.Equal(t, int64(500), a.price)
	uassert.Equal(t, int64(200), ClaimableOf(bob)-0)
	checkSolvency(t, base)
}

func TestReserveAndSingleBidder(cur realm, t *testing.T) {
	base := solvencyBase()
	// Single bidder above reserve pays the reserve.
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Single", "", 1_000, 1_000, 5, 5)
	testing.SetRealm(testing.NewUserRealm(carol))
	deposit(9_000)
	Bid(cross(cur), id, sealBid(id, carol, 8_000, saltC))
	testing.SkipHeights(5)
	testing.SetRealm(testing.NewUserRealm(carol))
	Reveal(cross(cur), id, 8_000, saltC)
	Settle(cross(cur), id)
	a := mustAuction(id)
	uassert.Equal(t, carol, a.winner)
	uassert.Equal(t, int64(1_000), a.price)

	// Bids below the reserve: no sale, full refunds.
	testing.SetRealm(testing.NewUserRealm(seller))
	id2 := Create(cross(cur), "Pricey", "", 10_000, 10_000, 5, 5)
	testing.SetRealm(testing.NewUserRealm(dave))
	deposit(10_000)
	Bid(cross(cur), id2, sealBid(id2, dave, 9_999, saltD))
	testing.SkipHeights(5)
	testing.SetRealm(testing.NewUserRealm(dave))
	Reveal(cross(cur), id2, 9_999, saltD)
	before := ClaimableOf(dave)
	Settle(cross(cur), id2)
	a2 := mustAuction(id2)
	uassert.Equal(t, address(""), a2.winner)
	uassert.Equal(t, before+10_000, ClaimableOf(dave))
	uassert.True(t, strings.Contains(Render(strconv.Itoa(id2)), "No winner"))
	checkSolvency(t, base)
}

func TestNoBids(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Nobody", "", 0, 1, 2, 2)
	testing.SkipHeights(2)
	before := ClaimableOf(seller)
	Settle(cross(cur), id)
	uassert.Equal(t, before, ClaimableOf(seller))
}

func TestBidGuards(cur realm, t *testing.T) {
	base := solvencyBase()
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Guards", "", 100, 200, 5, 5)

	testing.SetRealm(testing.NewUserRealm(seller))
	deposit(500)
	uassert.AbortsWithMessage(t, cur, "the seller cannot bid", func() { Bid(cross(cur), id, sealBid(id, seller, 100, saltA)) })

	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(199)
	uassert.AbortsContains(t, cur, "deposit must be between", func() { Bid(cross(cur), id, sealBid(id, alice, 100, saltA)) })

	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(chain.Coins{{Denom: "uatom", Amount: 500}})
	uassert.AbortsContains(t, cur, "send exactly one coin", func() { Bid(cross(cur), id, sealBid(id, alice, 100, saltA)) })

	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(chain.Coins{{Denom: Denom, Amount: 500}, {Denom: "uatom", Amount: 1}})
	uassert.AbortsContains(t, cur, "send exactly one coin", func() { Bid(cross(cur), id, sealBid(id, alice, 100, saltA)) })

	testing.SetRealm(testing.NewUserRealm(alice))
	testing.SetOriginSend(nil)
	uassert.AbortsContains(t, cur, "send exactly one coin", func() { Bid(cross(cur), id, sealBid(id, alice, 100, saltA)) })

	// A code realm in between (or maketx run) cannot use a phantom OriginSend.
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/middleman"))
	testing.SetOriginSend(chain.Coins{{Denom: Denom, Amount: 500}})
	uassert.AbortsContains(t, cur, "bids must be sent directly", func() { Bid(cross(cur), id, sealBid(id, alice, 100, saltA)) })

	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(500)
	uassert.AbortsWithMessage(t, cur, sealwax.ErrInvalidSeal.Error(), func() { Bid(cross(cur), id, "zz") })
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsWithMessage(t, cur, "auction not found", func() { Bid(cross(cur), 9999, sealBid(id, alice, 100, saltA)) })

	// Reveal guards.
	testing.SetRealm(testing.NewUserRealm(alice))
	deposit(500)
	Bid(cross(cur), id, sealBid(id, alice, 300, saltA))
	testing.SkipHeights(5)
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, sealwax.ErrNoCommitment.Error(), func() { Reveal(cross(cur), id, 300, saltB) })
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsContains(t, cur, "positive", func() { Reveal(cross(cur), id, 0, saltA) })
	uassert.AbortsWithMessage(t, cur, sealwax.ErrSealMismatch.Error(), func() { Reveal(cross(cur), id, 301, saltA) })
	Reveal(cross(cur), id, 300, saltA)
	checkSolvency(t, base)
}

func TestCreateValidation(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(seller))
	uassert.AbortsContains(t, cur, "title", func() { Create(cross(cur), " ", "", 0, 1, 5, 5) })
	uassert.AbortsContains(t, cur, "description", func() { Create(cross(cur), "T", strings.Repeat("x", MaxDescLen+1), 0, 1, 5, 5) })
	uassert.AbortsContains(t, cur, "invalid reserve", func() { Create(cross(cur), "T", "", -1, 1, 5, 5) })
	uassert.AbortsContains(t, cur, "minDeposit", func() { Create(cross(cur), "T", "", 10, 5, 5, 5) })
	uassert.AbortsContains(t, cur, "minDeposit", func() { Create(cross(cur), "T", "", 0, 0, 5, 5) })
	uassert.AbortsContains(t, cur, "phase lengths", func() { Create(cross(cur), "T", "", 0, 1, 0, 5) })
	uassert.AbortsContains(t, cur, "phase lengths", func() { Create(cross(cur), "T", "", 0, 1, 5, MaxWindow+1) })
}

func TestRenderPages(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(seller))
	id := Create(cross(cur), "Render <b>me</b> [x](y)", "desc", 0, 1, 5, 5)
	home := Render("")
	uassert.True(t, strings.Contains(home, "Sealed-Bid Auction House"))
	uassert.True(t, strings.Contains(home, "Solvency"))
	uassert.False(t, strings.Contains(home, "[x](y)"), home)
	calc := Render(strconv.Itoa(id) + "/seal?addr=" + string(alice) + "&bid=42&salt=" + saltA)
	uassert.True(t, strings.Contains(calc, sealBid(id, alice, 42, saltA)), calc)
	uassert.True(t, strings.Contains(Render("claim?addr="+string(alice)), "can claim"))
	uassert.True(t, strings.Contains(Render("abc"), "404"))
}
