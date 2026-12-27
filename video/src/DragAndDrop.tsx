import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Ground, Keys, MessageBox, Popup, Shot, clamp } from "./parts";

const PRESS = 18, POPUP = 24, GRAB = 68, DROP = 128;
// The way over: out through the empty space on the left, then up.
const FROM = [500, 292], VIA = [215, 300], TO = [176, 112];
const bend = (t: number, i: 0 | 1) => (1 - t) ** 2 * FROM[i] + 2 * t * (1 - t) * VIA[i] + t * t * TO[i];
const ARROWS = [0.3, 0.38, 0.46, 0.54, 0.62, 0.7, 0.78];   // where the arrowheads sit along it
const move = { ...clamp, easing: Easing.bezier(0.45, 0, 0.2, 1) };

/** Where they're going: the message box lights up, and arrowheads follow them there. */
const Trail = () => {
  const frame = useCurrentFrame();
  const go = interpolate(frame, [GRAB + 8, DROP - 6], [0, 1], move);
  const show = interpolate(frame, [GRAB + 4, GRAB + 12, DROP, DROP + 6], [0, 1, 1, 0], clamp);
  return (
    <>
      <div style={{ position: "absolute", left: 28, top: 20, width: 624, height: 140, boxSizing: "border-box", borderRadius: 27, border: "5px dashed #fff", opacity: show }} />
      <svg width="680" height="424" style={{ position: "absolute", inset: 0, opacity: show }}>
        {ARROWS.map((t) => {
          const [x, y] = [bend(t, 0), bend(t, 1)];
          const turn = (Math.atan2(bend(t + 0.01, 1) - y, bend(t + 0.01, 0) - x) * 180) / Math.PI;
          return <path key={t} d="M-6 -9L5 0L-6 9" transform={`translate(${x} ${y}) rotate(${turn})`} opacity={interpolate(go, [t, t + 0.08], [0, 1], clamp)} fill="none" stroke="#fff" strokeWidth="6" strokeLinecap="round" strokeLinejoin="round" />;
        })}
      </svg>
    </>
  );
};

/** The pointer comes in, takes all three out of the popup, and lets go over the message box. */
const Hand = () => {
  const frame = useCurrentFrame();
  const go = interpolate(frame, [GRAB + 8, DROP - 6], [0, 1], move);
  const x = interpolate(frame, [40, GRAB - 6], [700, FROM[0]], move) + bend(go, 0) - FROM[0];
  const y = interpolate(frame, [40, GRAB - 6], [440, FROM[1]], move) + bend(go, 1) - FROM[1];
  return (
    <div style={{ position: "absolute", left: x, top: y, opacity: interpolate(frame, [DROP + 22, DROP + 30], [1, 0], clamp) }}>
      {frame >= GRAB && frame < DROP && [3, 2, 1].map((n) => (
        <div key={n} style={{ position: "absolute", left: -66 + (n - 1) * 13, top: -48 - (n - 1) * 11, rotate: `${(n - 1) * 4 - 3}deg`, borderRadius: 10, boxShadow: "0 8px 18px rgba(0,0,0,.4)" }}>
          <Shot n={n} width={134} />
        </div>
      ))}
      <svg viewBox="0 0 24 24" width="46" style={{ position: "absolute", left: -8, top: -4, scale: frame >= GRAB && frame < DROP ? 0.88 : 1, filter: "drop-shadow(0 2px 3px rgba(0,0,0,.4))" }}>
        <path d="M5 2.5v16.2l4.3-4 2.7 6.3 3-1.3-2.7-6.1h5.9Z" fill="#111" stroke="#fff" strokeWidth="1.6" strokeLinejoin="round" />
      </svg>
    </div>
  );
};

export const DragAndDrop = () => (
  <Ground color="#1c5fd0">
    <MessageBox lands={DROP} />
    <Keys presses={[PRESS]} />
    <Trail />
    <Popup from={POPUP} to={DROP} width={296}>
      <div style={{ background: "#eceaf0", borderRadius: 11, display: "grid", placeItems: "center", padding: "7px 0" }}><Shot n={1} width={158} /></div>
      <div style={{ textAlign: "center", fontWeight: 700, fontSize: 24, marginTop: 7 }}>Drag these 3 shots</div>
    </Popup>
    <Hand />
  </Ground>
);
