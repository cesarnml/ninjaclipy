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

function paste() {
  press()
  if (still.matches) return
  const from = ninja.getBoundingClientRect()
  const hand = { x: from.left + from.width * .95, y: from.top + from.height * .37 }
  shots.forEach((shot, i) => {
    shot.getAnimations().forEach(a => a.cancel())
    const to = shot.getBoundingClientRect()
    const dx = hand.x - (to.left + to.width / 2), dy = hand.y - (to.top + to.height / 2)
    shot.animate([
      { transform: `translate(${dx}px, ${dy}px) rotate(-200deg) scale(.15)`, opacity: 0 },
      { opacity: 1, offset: .12 },
      { transform: 'translate(0, 0) rotate(5deg) scale(1.07)', offset: .82 },
      { transform: 'none', opacity: 1 },
    ], { duration: 560, delay: 170 + i * 170, easing: 'cubic-bezier(.3,.1,.3,1)', fill: 'backwards' })
  })
}

keys.addEventListener('click', paste)
// The real shortcut works here too (unless NinjaClipy is running and gets it first).
addEventListener('keydown', e => {
  if (e.altKey && e.metaKey && e.code === 'KeyV' && !e.repeat) { e.preventDefault(); paste() }
})
// Play once on arrival, when the art is ready.
ninja.decode().catch(() => {}).then(() => setTimeout(paste, 500))

// "See how" opens the folded setup steps on its way there.
const setup = document.querySelector('#setup details')
const unfold = () => { if (location.hash === '#setup') setup.open = true }
addEventListener('hashchange', unfold)
document.querySelectorAll('a[href="#setup"]').forEach(a => a.addEventListener('click', () => { setup.open = true }))
unfold()
