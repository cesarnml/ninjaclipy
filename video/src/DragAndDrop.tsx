import { Easing, interpolate, useCurrentFrame } from "remotion";
import { Ground, Keys, MessageBox, Popup, Shot, clamp } from "./parts";

const PRESS = 24, POPUP = 30, GRAB = 78, DROP = 122;
const move = { ...clamp, easing: Easing.bezier(0.45, 0, 0.2, 1) };

/** The pointer comes in, takes all three out of the popup, and lets go over the message box. */
const Hand = () => {
  const frame = useCurrentFrame();
  const x = interpolate(frame, [48, GRAB - 6, GRAB + 6, DROP], [700, 520, 520, 330], move);
  const y = interpolate(frame, [48, GRAB - 6, GRAB + 6, DROP], [440, 292, 292, 92], move);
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
    <Popup from={POPUP} to={DROP} width={296}>
      <div style={{ background: "#eceaf0", borderRadius: 11, display: "grid", placeItems: "center", padding: "7px 0" }}><Shot n={1} width={158} /></div>
      <div style={{ textAlign: "center", fontWeight: 700, fontSize: 24, marginTop: 7 }}>Drag these 3 shots</div>
    </Popup>
    <Hand />
  </Ground>
);
