"""Play a full Sealwax story on the local gnodev node and capture gnoweb pages.

Run with a FRESH node (scripts/dev.sh -no-watch). Writes PNGs to video/build/shots/.
"""
import json, os, subprocess, sys, time, urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SHOTS = os.path.join(ROOT, 'video', 'build', 'shots')
os.makedirs(SHOTS, exist_ok=True)
NS = 'g1d26su85r8rxtr4lwjz4vlecektqqknlet2ez60'
WEB = 'http://127.0.0.1:8888'
ENV = dict(os.environ)


def sh(cmd, **kw):
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, shell=isinstance(cmd, str), env=ENV, **kw)
    if r.returncode != 0:
        print(r.stdout[-1500:], r.stderr[-1500:])
        raise SystemExit(f'failed: {cmd}')
    return r.stdout


ADDR = {}
for line in sh('. ./env.sh && gnokey list').splitlines():
    parts = line.split()
    if len(parts) > 5 and parts[2] == '(local)':
        ADDR[parts[1]] = parts[5]


def height():
    with urllib.request.urlopen('http://127.0.0.1:26657/status') as f:
        return int(json.load(f)['result']['sync_info']['latest_block_height'])


def call(key, realm, func, *args, send=None):
    env = f'SEND={send} ' if send else ''
    q = ' '.join("'" + str(a).replace("'", "'\\''") + "'" for a in args)
    out = sh(f'{env}scripts/call.sh {key} {realm} {func} {q}')
    h = [l for l in out.splitlines() if l.startswith('HEIGHT:')]
    print(f'  {key:6} {realm}.{func}({", ".join(map(str, args))[:60]}) -> block {h[0].split()[-1] if h else "?"}')
    time.sleep(1.2)
    return int(h[0].split()[-1]) if h else height()


def burn():
    sh(f". ./env.sh && cat .gnohome/password | gnokey maketx send -insecure-password-stdin -send 1ugnot -to {ADDR['tavern']} "
       f"-gas-fee 100000ugnot -gas-wanted 2000000 -broadcast -chainid dev -remote 127.0.0.1:26657 tavern")
    time.sleep(1.2)


def advance_to(h):
    while height() < h:
        burn()
    print(f'  ... chain at block {height()}')


def seal(round_id, key, value, salt):
    return sh(['scripts/seal.sh', round_id, ADDR[key], str(value), salt]).split()[1]


def shoot(jobs):
    path = os.path.join(ROOT, 'video', 'build', 'jobs.json')
    for j in jobs:
        j['out'] = os.path.join(SHOTS, j['out'])
        for a in j.get('actions', []):
            if 'out' in a:
                a['out'] = os.path.join(SHOTS, a['out'])
    json.dump(jobs, open(path, 'w'))
    print(sh(['node', 'video/tools/shoot.mjs', path]).strip())


def url(realm, path=''):
    return f'{WEB}/r/{NS}/sealwax/{realm}' + (':' + path if path else '')


SALT = {k: f'{k}-salt-{os.urandom(8).hex()}' for k in ('tavern', 'alice', 'bob', 'carol')}
W = 40  # phase length in blocks (gnodev makes ~2 blocks per tx)

print('== setup')
shoot([{'url': url('auction'), 'out': '00_auction_home_empty.png', 'full': True}])
ha = call('tavern', 'auction', 'Create', 'The last cask of Dragonfire Ale',
          'Aged 300 years in the cellar of the Gnome Tavern. One cask, one winner.', 1000000, 1000000, W, W)
hb = call('bob', 'ballot', 'NewPoll', 'What should the bard play tonight?',
          'Ballad of the Gnome King;Drunken Sailor jig;Tavern brawl polka;Silence, please', '', W, W)
hd = call('tavern', 'dice', 'NewTable', 'Friday night at the Gnome Tavern', '', W, W)
RA, RB, RD = f'gno.land/r/{NS}/sealwax/auction:1', f'gno.land/r/{NS}/sealwax/ballot:1', f'gno.land/r/{NS}/sealwax/dice:1'

print('== sealing')
bids = {'alice': (3200000, '5000000ugnot'), 'bob': (2500000, '2500000ugnot'), 'carol': (4000000, '4000000ugnot')}
call('alice', 'auction', 'Bid', 1, seal(RA, 'alice', bids['alice'][0], SALT['alice']), send=bids['alice'][1])
shoot([{'url': url('auction', '1'), 'out': '10_auction_commit_1bid.png', 'full': True},
       {'url': url('auction', '1'), 'out': '11_calc_filled.png', 'full': False, 'actions': [
           {'type': 'scrollTo', 'sel': 'form[action*="seal"], .gno-form'},
           {'type': 'fill', 'sel': 'input[name="addr"]', 'value': ADDR['bob']},
           {'type': 'fill', 'sel': 'input[name="bid"]', 'value': str(bids['bob'][0])},
           {'type': 'fill', 'sel': 'input[name="salt"]', 'value': SALT['bob']},
           {'type': 'wait', 'ms': 300}]},
       {'url': url('auction', f'1/seal?addr={ADDR["bob"]}&bid={bids["bob"][0]}&salt={SALT["bob"]}'),
        'out': '12_calc_result.png', 'full': True}])
call('bob', 'auction', 'Bid', 1, seal(RA, 'bob', bids['bob'][0], SALT['bob']), send=bids['bob'][1])
call('carol', 'auction', 'Bid', 1, seal(RA, 'carol', bids['carol'][0], SALT['carol']), send=bids['carol'][1])

votes = {'alice': 1, 'bob': 2, 'carol': 1, 'tavern': 3}
for k, v in votes.items():
    call(k, 'ballot', 'Vote', 1, seal(RB, k, v, SALT[k]))
words = {'alice': 'fortune favours the bold', 'bob': 'one more round', 'carol': 'snake eyes', 'tavern': 'house always wins'}
for k, v in words.items():
    call(k, 'dice', 'Join', 1, seal(RD, k, v, SALT[k]))
shoot([{'url': url('auction', '1'), 'out': '13_auction_commit_full.png', 'full': True},
       {'url': url('ballot', '1'), 'out': '20_ballot_commit.png', 'full': True},
       {'url': url('dice', '1'), 'out': '30_dice_commit.png', 'full': True},
       {'url': url('auction'), 'out': '01_auction_home.png', 'full': True}])

print('== reveal phase')
advance_to(max(ha, hb, hd) + W)
call('alice', 'auction', 'Reveal', 1, bids['alice'][0], SALT['alice'])
call('bob', 'auction', 'Reveal', 1, bids['bob'][0], SALT['bob'])
shoot([{'url': url('auction', '1'), 'out': '14_auction_reveal.png', 'full': True}])
for k, v in votes.items():
    call(k, 'ballot', 'Reveal', 1, v, SALT[k])
for k in ('alice', 'bob', 'tavern'):
    call(k, 'dice', 'Reveal', 1, words[k], SALT[k])
shoot([{'url': url('dice', '1'), 'out': '31_dice_reveal.png', 'full': True}])
call('carol', 'dice', 'Reveal', 1, words['carol'], SALT['carol'])
shoot([{'url': url('dice', '1'), 'out': '32_dice_results.png', 'full': True}])

print('== closed')
advance_to(max(ha, hb, hd) + 2 * W)
shoot([{'url': url('auction', '1'), 'out': '15_auction_closed.png', 'full': True}])
call('bob', 'auction', 'Settle', 1)
shoot([{'url': url('auction', '1'), 'out': '16_auction_settled.png', 'full': True},
       {'url': url('auction', f'claim?addr={ADDR["alice"]}'), 'out': '17_claim_alice.png', 'full': False}])
call('alice', 'auction', 'Claim')
call('tavern', 'auction', 'Claim')
shoot([{'url': url('auction'), 'out': '18_auction_home_after.png', 'full': True},
       {'url': url('ballot', '1'), 'out': '21_ballot_results.png', 'full': True},
       {'url': f'{WEB}/p/{NS}/sealwax/v1', 'out': '40_package.png', 'full': True},
       {'url': f'{WEB}/p/{NS}/sealwax/v1$source&file=sealwax.gno', 'out': '41_package_source.png', 'full': False},
       {'url': url('auction') + '$help', 'out': '42_auction_help.png', 'full': True}])
json.dump({'addr': ADDR, 'salts': SALT}, open(os.path.join(ROOT, 'video', 'build', 'scenario.json'), 'w'), indent=1)
print('done')
