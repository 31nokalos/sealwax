"""Assemble video/demo.mp4 from gnoweb screenshots, macOS `say` narration and burned-in captions."""
import json, os, re, subprocess, wave, contextlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
FF = '/Users/godmode/apps/video-briefing-studio/node_modules/ffmpeg-static/ffmpeg'
B = os.path.join(ROOT, 'build'); SH = os.path.join(B, 'shots'); OUT = os.path.join(B, 'scenes')
os.makedirs(OUT, exist_ok=True)
LEAD, TAIL = 0.5, 0.8
VOICE, RATE = 'Samantha', '168'

def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(' '.join(cmd)[:300] + '\n' + r.stderr[-2000:])
    return r

def img_h(p):
    with open(p, 'rb') as f:
        d = f.read(24)
    w, h = int.from_bytes(d[16:20], 'big'), int.from_bytes(d[20:24], 'big')
    return w, h

def ts(t):
    h, rem = divmod(t, 3600); m, s = divmod(rem, 60)
    return f'{int(h):02d}:{int(m):02d}:{int(s):02d},{int(round((s - int(s)) * 1000)):03d}'

script = json.load(open(os.path.join(ROOT, 'script.json')))
srt, t_global, parts = [], 0.0, []
for sc in script:
    sid = sc['id']
    aiff, wav = f'{OUT}/{sid}.aiff', f'{OUT}/{sid}.wav'
    run(['say', '-v', VOICE, '-r', RATE, '-o', aiff, sc['text']])
    run([FF, '-y', '-loglevel', 'error', '-i', aiff, '-ar', '48000', '-ac', '1', wav])
    with contextlib.closing(wave.open(wav)) as w:
        vo = w.getnframes() / w.getframerate()
    T = LEAD + vo + TAIL
    shots = sc['shots']
    per = T / len(shots)
    clips = []
    for i, s in enumerate(shots):
        src = os.path.join(SH, s['img'])
        w, h = img_h(src)
        H = round(h * 1920 / w)  # height after scaling to 1920 wide
        maxy = max(0, H - 1080)
        y0 = min(maxy, round(s.get('y0', 0) * 1920 / w))
        y1 = min(maxy, round(s.get('y1', maxy) * 1920 / w))
        d = per
        # ease-in-out pan from y0 to y1 between 15% and 85% of the shot; slow zoom on stills
        p = f"clip((t-{d*0.15:.3f})/{max(d*0.7, 0.01):.3f},0,1)"
        y = f"{y0}+({y1}-{y0})*(3*pow({p},2)-2*pow({p},3))"
        vf = (f"scale=1920:-2:flags=lanczos,crop=1920:1080:0:'{y}',"
              f"fps=30,format=yuv420p")
        if y0 == y1:
            vf = (f"scale=1920:-2:flags=lanczos,crop=1920:1080:0:{y0},"
                  f"scale=2112:1188,zoompan=z='min(1+0.0006*on,1.06)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s=1920x1080:fps=30,format=yuv420p")
        clip = f'{OUT}/{sid}_{i}.mp4'
        run([FF, '-y', '-loglevel', 'error', '-loop', '1', '-framerate', '30', '-t', f'{d:.3f}', '-i', src, '-vf', vf,
             '-c:v', 'libx264', '-preset', 'medium', '-crf', '19', '-r', '30', '-t', f'{d:.3f}', clip])
        clips.append(clip)
    # join shots of the scene with short crossfades
    if len(clips) == 1:
        vid = clips[0]
    else:
        vid = f'{OUT}/{sid}_v.mp4'
        inputs, fc, prev, off = [], '', '0:v', 0.0
        for c in clips:
            inputs += ['-i', c]
        X = 0.4
        for i in range(1, len(clips)):
            off += per - X if i == 1 else per - X
            fc += f"[{prev}][{i}:v]xfade=transition=fade:duration={X}:offset={off:.3f}[x{i}];"
            prev = f'x{i}'
        fc = fc.rstrip(';')
        run([FF, '-y', '-loglevel', 'error', *inputs, '-filter_complex', fc, '-map', f'[{prev}]',
             '-c:v', 'libx264', '-preset', 'medium', '-crf', '19', '-r', '30', vid])
    # pad video to exactly T, audio lead/tail
    run([FF, '-y', '-loglevel', 'error', '-i', vid, '-i', wav, '-filter_complex',
         f"[0:v]tpad=stop_mode=clone:stop_duration=2,trim=duration={T:.3f},setpts=PTS-STARTPTS[v];"
         f"[1:a]adelay={int(LEAD*1000)},apad,atrim=duration={T:.3f}[a]",
         '-map', '[v]', '-map', '[a]', '-c:v', 'libx264', '-preset', 'medium', '-crf', '19', '-r', '30',
         '-c:a', 'aac', '-b:a', '160k', '-ar', '48000', f'{OUT}/{sid}_final.mp4'])
    parts.append(f'{OUT}/{sid}_final.mp4')
    # captions: sentence chunks timed by characters
    chunks = []
    for sent in re.split(r'(?<=[.?!:])\s+', sc['text']):
        words = sent.split()
        while len(words) > 14:
            chunks.append(' '.join(words[:10])); words = words[10:]
        if words: chunks.append(' '.join(words))
    total = sum(len(c) for c in chunks)
    t = t_global + LEAD
    for c in chunks:
        dd = vo * len(c) / total
        srt.append((t, t + dd - 0.05, c)); t += dd
    print(f'{sid:12} vo {vo:5.1f}s scene {T:5.1f}s shots {len(shots)}')
    t_global += T

with open(f'{B}/captions.srt', 'w') as f:
    for i, (a, b, c) in enumerate(srt, 1):
        f.write(f'{i}\n{ts(a)} --> {ts(b)}\n{c}\n\n')
with open(f'{OUT}/list.txt', 'w') as f:
    f.writelines(f"file '{p}'\n" for p in parts)
run([FF, '-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-i', f'{OUT}/list.txt', '-c', 'copy', f'{B}/joined.mp4'])
style = "FontName=Helvetica,FontSize=15,PrimaryColour=&H00FFFFFF,BackColour=&HA0000000,BorderStyle=4,Outline=0,Shadow=0,MarginV=26,Alignment=2"
run([FF, '-y', '-loglevel', 'error', '-i', f'{B}/joined.mp4',
     '-vf', f"subtitles={B}/captions.srt:force_style='{style}'",
     '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11', '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p',
     '-c:a', 'aac', '-b:a', '160k', '-ar', '48000', '-movflags', '+faststart', os.path.join(ROOT, 'demo.mp4')])
import shutil; shutil.copy(f'{B}/captions.srt', os.path.join(ROOT, 'demo.srt'))
print('total', round(t_global, 1), 's ->', os.path.join(ROOT, 'demo.mp4'))
