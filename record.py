# Records the landing page's scenes as looping pictures for the README, which can't run them.
#   uv run --with playwright python record.py [hero tokens zoom]
# Needs Google Chrome and img2webp (brew install webp). Writes site/readme/<scene>.webp.
import functools, http.server, subprocess, sys, tempfile, threading, time
from pathlib import Path
from playwright.sync_api import sync_playwright

HERE = Path(__file__).resolve().parent
SLOW, STEP = 6, 50  # played six times slower, so there's time to take a picture every 50 ms of it
# what to click, what to picture, the space around it, how long it plays, how long it rests at the end (ms)
SCENES = {
    'hero': ('.keys', '#demo', 24, 2900, 2600),
    'tokens': ('.tokens', '.tokens', 24, 4300, 3000),
    'zoom': ('.zoom', '.zoom', 24, 7500, 2000),
}
CLOCK = f"""(() => {{ const later = setTimeout, now = performance.now.bind(performance), frame = requestAnimationFrame
  window.setTimeout = (f, ms, ...a) => later(f, (ms || 0) * {SLOW}, ...a)
  performance.now = () => now() / {SLOW}
  window.requestAnimationFrame = f => frame(() => f(performance.now())) }})()"""
STYLE = 'nav, .pick, .pitch p:not(.says) { display: none !important } .demo { margin-block: 0 !important } .agent, .side { border-top-left-radius: 16px !important } html { scroll-behavior: auto !important } ::-webkit-scrollbar { display: none }'

class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass

def record(name):
    button, what, pad, plays, rests = SCENES[name]
    web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Quiet, directory=str(HERE / 'site')))
    threading.Thread(target=web.serve_forever, daemon=True).start()
    with sync_playwright() as p, tempfile.TemporaryDirectory() as tmp:
        browser = p.chromium.launch(channel='chrome')
        page = browser.new_page(viewport={'width': 900, 'height': 900}, device_scale_factor=1.5)
        page.add_init_script(CLOCK)
        page.goto(f'http://127.0.0.1:{web.server_port}/')
        page.add_style_tag(content=STYLE + (' main, footer { display: none }' if name == 'hero' else ''))
        page.evaluate('document.fonts.ready')
        cdp = page.context.new_cdp_session(page)
        cdp.send('Animation.enable')
        cdp.send('Animation.setPlaybackRate', {'playbackRate': 1 / SLOW})
        page.evaluate(f"scrollTo(0, document.querySelector('{what}').getBoundingClientRect().top + scrollY - {pad})")
        page.wait_for_timeout(4500 if name == 'hero' else 1500)  # its own start on arrival
        box = page.evaluate(f"(() => {{ const r = document.querySelector('{what}').getBoundingClientRect(); return [r.x, r.y, r.width, r.height] }})()")
        clip = {'x': max(0, box[0] - pad), 'y': max(0, box[1] - pad), 'width': min(900, box[2] + 2 * pad), 'height': box[3] + 2 * pad}
        page.evaluate(f"document.querySelector('{button}').click()")
        start, args, late = time.monotonic(), [], 0
        n = plays // STEP
        for i in range(n):
            wait = start + i * STEP * SLOW / 1000 - time.monotonic()
            if wait > 0: page.wait_for_timeout(wait * 1000)
            else: late = max(late, -wait)
            f = f'{tmp}/{i:03}.png'
            page.screenshot(path=f, clip=clip)
            args += ['-d', str(rests if i == n - 1 else STEP), '-lossy', '-q', '85', '-m', '4', f]
        if name == 'tokens': assert page.inner_text('.tokens b') == '1,176', page.inner_text('.tokens b')
        browser.close()
        out = HERE / 'site/readme' / f'{name}.webp'
        subprocess.run(['img2webp', '-loop', '0', '-kmin', '1', '-kmax', '8', *args, '-o', str(out)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(f'{out.name}: {out.stat().st_size // 1024} KB, {n} frames, at most {late * 1000:.0f} ms late')
    web.shutdown()

for name in sys.argv[1:] or SCENES: record(name)
