# Submission draft — Gnome Tavern (DoraHacks)

> Draft for the owner. Nothing has been submitted. Fill the TODO links after the repo is made public,
> the packages are deployed on Onyx and the video is uploaded.

**Project name:** Sealwax

**Tagline:** Wax-sealed envelopes for Gno — a reusable commit–reveal engine for sealed bids, secret ballots and fair dice.

**Description (~150 words):**

On a public chain the last mover always wins: whoever acts last can read everyone else's bid, vote or
move and react to it. Sealwax is a reusable Gno package (`p/.../sealwax/v1`) that fixes this with
commit–reveal, done once and done carefully. A realm creates a `Round` with block-height deadlines;
participants publish a salted SHA-256 seal that is bound to the round and to their own address
(no replays, no copy-cat seals), then open it after the deadline. The package enforces phases, limits and
a home-realm guard so a leaked round can't be touched by other realms, and turns opened secrets into
unbiased shared randomness (`Seed`, `Draw`, `Shuffle`). A companion package renders timelines,
countdowns and participant tables for gnoweb. Three demo realms import it: a Vickrey sealed-bid auction
with real ugnot deposits, burned forfeits and pull refunds, a sealed-ballot poll with optional voter
lists, and a dice table that is void unless everyone opens. 42 tests, incl. an attacker-realm filetest.

**Track / tags:** Gno.land · Infrastructure / reusable packages · Developer tooling · Games & social · commit-reveal · auctions · voting · randomness

**What makes it reusable:** one import, three calls (`NewRound`, `Commit`, `Reveal`), value copies only,
documented seal format with a shell one-liner (`scripts/seal.sh`) and a fixed test vector. Any realm that
needs simultaneous moves (games, auctions, voting, raffles, RNG) can build on it.

**Links:**
- Repository: TODO (currently private: `github.com/31nokalos/sealwax`)
- Package: `gno.land/p/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/v1` — TODO confirm live on Onyx
- Realms: https://onyx.testnets.gno.land/r/g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60/sealwax/auction · `/ballot` · `/dice` — TODO confirm live
- Demo video: TODO (local draft: `video/demo.mp4`)

**Team:** Julian Boeer (GitHub `31nokalos`)
