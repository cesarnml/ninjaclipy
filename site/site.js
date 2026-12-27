// The hero demo: the keys go down, and the ninja throws three screenshots into the chat box.
// The page is drawn with the shots already landed, so without this script nothing is missing.
const hero = document.getElementById('demo')
const keys = hero.querySelector('.keys')
const ninja = hero.querySelector('.ninja')
const shots = [...hero.querySelectorAll('.shots svg')]
const still = matchMedia('(prefers-reduced-motion: reduce)')

function press() {
  hero.classList.add('pressed')
  setTimeout(() => hero.classList.remove('pressed'), 190)
}

// Each throw takes a second, half a second apart, on a curve: up a little out of his hand, then down into its place.
const gap = 500, flight = 1050
function paste() {
  press()
  stopDrag()
  if (still.matches) return
  if (root.dataset.pill === 'blue') return drag()
  const from = ninja.getBoundingClientRect()
  const hand = { x: from.left + from.width * .95, y: from.top + from.height * .37 }
  ninja.getAnimations().forEach(a => a.cancel())
  shots.forEach((shot, i) => {
    shot.getAnimations().forEach(a => a.cancel())
    const to = shot.getBoundingClientRect()
    const dx = hand.x - (to.left + to.width / 2), dy = hand.y - (to.top + to.height / 2)
    const lift = Math.min(60, Math.abs(dy) * .16)
    const path = Array.from({ length: 13 }, (_, n) => {
      const t = n / 12, left = 1 - t
      return { transform: `translate(${dx * left}px, ${dy * (1 - t * t) - lift * 4 * t * left}px) rotate(${-80 * left}deg) scale(${.4 + .66 * t})`, opacity: n ? 1 : 0, offset: t * .88 }
    })
    const delay = 170 + i * gap
    shot.animate([...path, { transform: 'none', opacity: 1 }], { duration: flight, delay, fill: 'backwards' })
    // He leans into it. rotate and translate, so riding the key down (transform) still works.
    ninja.animate([
      { rotate: '0deg', translate: '0 0' }, { rotate: '-5deg', translate: '-3% 0', offset: .3 },
      { rotate: '7deg', translate: '4% 0', offset: .55 }, { rotate: '0deg', translate: '0 0' },
    ], { duration: 420, delay: Math.max(0, delay - 170), easing: 'ease-out' })
  })
}

// Drag & Drop's demo: the popup shows up, and the pointer drags all three into the chat box.
const root = document.documentElement
const agent = hero.querySelector('.agent'), offer = hero.querySelector('.offer'), held = hero.querySelector('.drag')
const heldShots = [...held.querySelectorAll('svg:not(.arrow)')]
let moves = []
function stopDrag() { moves.forEach(a => a.cancel()); moves = [] }
function drag() {
  shots.forEach(s => s.getAnimations().forEach(a => a.cancel()))
  const total = 3900, at = ms => ms / total
  const frame = agent.getBoundingClientRect(), from = offer.getBoundingClientRect(), to = shots[1].getBoundingClientRect()
  const spot = (r, dx = 0, dy = 0) => `translate(${r.left - frame.left + r.width / 2 + dx}px, ${r.top - frame.top + r.height / 2 + dy}px)`
  const go = (el, steps) => moves.push(el.animate(steps, { duration: total, fill: 'backwards' }))
  go(offer, [{ opacity: 0, transform: 'translateY(10px)' }, { opacity: 0, transform: 'translateY(10px)', offset: at(200) }, { opacity: 1, transform: 'none', offset: at(380) },
    { opacity: 1, transform: 'none', offset: at(3050) }, { opacity: 0, transform: 'none', offset: at(3300) }, { opacity: 0, transform: 'none' }])
  go(held, [{ opacity: 0, transform: spot(from, 70, 90) }, { opacity: 0, transform: spot(from, 70, 90), offset: at(650) }, { opacity: 1, transform: spot(from, 60, 76), offset: at(750), easing: 'ease-in-out' },
    { opacity: 1, transform: spot(from), offset: at(1300) }, { opacity: 1, transform: spot(from), offset: at(1650), easing: 'cubic-bezier(.45, 0, .3, 1)' },
    { opacity: 1, transform: spot(to), offset: at(2650) }, { opacity: 1, transform: spot(to), offset: at(3300) }, { opacity: 0, transform: spot(to, 10, 14), offset: at(3600) }, { opacity: 0, transform: spot(to, 10, 14) }])
  heldShots.forEach(s => go(s, [{ opacity: 0 }, { opacity: 0, offset: at(1450) }, { opacity: .95, offset: at(1600) }, { opacity: .95, offset: at(2800) }, { opacity: 0, offset: at(2880) }, { opacity: 0 }]))
  shots.forEach((s, i) => go(s, [{ opacity: 0, scale: .8 }, { opacity: 0, scale: .8, offset: at(2800 + i * 70) }, { opacity: 1, scale: 1.05, offset: at(2960 + i * 70) }, { opacity: 1, scale: 1, offset: at(3080 + i * 70) }, { opacity: 1, scale: 1 }]))
}

// Red or blue: the page takes the color, and the demo plays it.
const picks = document.querySelectorAll('[data-pick]')
picks.forEach(b => b.addEventListener('click', () => {
  const pill = b.dataset.pick
  if (pill === root.dataset.pill) return paste()
  const inHand = b.closest('.pick')?.querySelector('.shades').getBoundingClientRect(), r = b.getBoundingClientRect()
  root.style.setProperty('--x', (inHand ? inHand.left + inHand.width * (pill === 'red' ? .22 : .78) : r.left + r.width / 2) + 'px')
  root.style.setProperty('--y', (inHand ? inHand.top + inHand.height * .73 : r.top + r.height / 2) + 'px')
  const turn = () => {
    stopDrag()
    root.dataset.pill = pill
    hero.querySelectorAll('.pick button').forEach(p => p.setAttribute('aria-pressed', p.dataset.pick === pill))
  }
  if (!document.startViewTransition || still.matches) { turn(); paste(); return }
  document.startViewTransition(turn).finished.catch(() => {}).then(paste)
}))

keys.addEventListener('click', paste)
// The real shortcut works here too (unless NinjaClipy is running and gets it first).
addEventListener('keydown', e => {
  if (e.altKey && e.metaKey && e.code === 'KeyV' && !e.repeat) { e.preventDefault(); paste() }
})
// Play once on arrival, when the art is ready. Where the chat box is further down (phones), once more when you get to it.
ninja.decode().catch(() => {}).then(() => setTimeout(() => {
  paste()
  const box = hero.querySelector('.box')
  if (box.getBoundingClientRect().bottom <= innerHeight) return
  new IntersectionObserver((seen, eye) => { if (seen.some(s => s.isIntersecting)) { eye.disconnect(); paste() } }, { threshold: .8 }).observe(box)
}, 500))

// The scenes further down: classes added on a clock, [ms, class], with a - to take one off. site.css does the moving.
// They're drawn finished, start once all of one is on screen (or as much as fits), and play again on a click.
const price = document.querySelector('.tokens b')
let falling
function count() {
  const start = performance.now()
  const tick = now => {
    const t = Math.min(1, Math.max(0, now - start) / 700)
    price.textContent = Math.round(3528 - 2352 * (1 - (1 - t) ** 3)).toLocaleString('en-US')
    if (t < 1) falling = requestAnimationFrame(tick)
  }
  falling = requestAnimationFrame(tick)
}
const scenes = {
  dupes: [[600, 'down'], [790, '-down'], [900, 'drop'], [1500, 'told']],
  tokens: [[900, 'down'], [1090, '-down'], [1150, 'slash'], [1480, 'shrink'], [1480, 'count'], [2250, 'sold'], [3100, 'look']],
  zoom: [[700, 'go'], [1350, 'tap'], [1470, 'open'], [1470, '-pk'], [2400, 'at2'], [2800, 'at3'], [3200, 'at4'],
    [3900, 'px'], [3930, 'x4'], [4150, '-px'], [4800, 'at5'], [5500, 'pp'], [5530, 'pen-on'], [5750, '-pp'], [6000, 'draw']],
  shelf: [[500, 'c1'], [900, 'shift'], [1200, 'c2'], [1200, 'band-on'], [1300, 's4'], [1700, 's3'], [2150, 'band-off'], [2250, '-shift'],
    [2550, 'drag'], [2800, 'c3'], [3900, 'drop'], [4500, 'bye']],
}
for (const [name, steps] of Object.entries(scenes)) {
  const el = document.querySelector('.scene.' + name)
  let clock = []
  const step = s => {
    if (s === 'count') count()
    else if (/^at\d$/.test(s)) el.dataset.at = s[2]
    else if (s[0] === '-') el.classList.remove(s.slice(1))
    else el.classList.add(s)
  }
  // Back to the first frame, without moving there.
  const ready = () => {
    clock.forEach(clearTimeout)
    el.className = `scene ${name} run cut`
    if (name === 'tokens') { cancelAnimationFrame(falling); price.textContent = '3,528' }
    if (name === 'zoom') { el.dataset.at = 1; el.classList.add('pk', 'up') }  // the popup is up already, its keys held
    el.offsetWidth
    el.classList.remove('cut')
  }
  const play = () => { ready(); clock = steps.map(([ms, s]) => setTimeout(step, ms, s)) }
  if (still.matches) continue
  ready()
  el.disabled = false
  el.setAttribute('aria-label', 'Replay. ' + el.getAttribute('aria-label'))
  el.addEventListener('click', play)
  let on = false
  new IntersectionObserver(seen => {
    const s = seen.at(-1)  // a quick jump can report more than one; the last is where it is now
    if (!on && s.intersectionRatio >= Math.min(.98, .9 * innerHeight / s.boundingClientRect.height)) { on = true; play() }
    else if (on && !s.isIntersecting) { on = false; ready() }
  }, { threshold: Array.from({ length: 51 }, (_, n) => n / 50) }).observe(el)
}
