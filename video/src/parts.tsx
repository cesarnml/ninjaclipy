import type { ReactNode } from "react";
import { AbsoluteFill, Easing, Img, interpolate, staticFile, useCurrentFrame } from "remotion";
import { samples } from "./samples";

export const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;
const out = Easing.bezier(0.16, 1, 0.3, 1);

/** Colored like the pill it belongs to. */
export const Ground = ({ color, children }: { color: string; children: ReactNode }) => (
  <AbsoluteFill style={{ background: color, fontFamily: "Red Hat Display", fontWeight: 500, color: "#f2f0ee" }}>
    <svg width="0" height="0" style={{ position: "absolute" }}><defs dangerouslySetInnerHTML={{ __html: samples }} /></svg>
    {children}
  </AbsoluteFill>
);

export const Shot = ({ n, width }: { n: number; width: number }) => (
  <svg width={width} height={width * 0.75} style={{ display: "block", borderRadius: width * 0.07 }}><use href={`#s${n}`} /></svg>
);

/** An agent's message box. It grows as the screenshots land in it, one after the other from `lands`. */
export const MessageBox = ({ lands }: { lands: number }) => {
  const frame = useCurrentFrame();
  return (
    <div style={{ position: "absolute", left: 34, top: 26, width: 612, background: "#232127", borderRadius: 22, padding: "20px 22px 18px", boxSizing: "border-box", boxShadow: "0 14px 30px rgba(0,0,0,.28)" }}>
      <div style={{ display: "flex", gap: 14, overflow: "hidden", height: interpolate(frame, [lands - 4, lands + 6], [0, 106], { ...clamp, easing: out }) }}>
        {[1, 2, 3].map((n, i) => (
          <div key={n} style={{
            opacity: interpolate(frame, [lands + i * 3, lands + 4 + i * 3], [0, 1], clamp),
            scale: interpolate(frame, [lands + i * 3, lands + 12 + i * 3], [0.6, 1], { ...clamp, easing: Easing.bezier(0.34, 1.56, 0.64, 1) }),
          }}><Shot n={n} width={122} /></div>
        ))}
      </div>
      <div style={{ fontSize: 28, lineHeight: 1.2 }}>Fix these three things.</div>
      <div style={{ display: "flex", alignItems: "center", gap: 12, marginTop: 14, color: "#aaa4ad", fontSize: 21 }}>
        <span style={{ fontSize: 34, lineHeight: 0.8 }}>+</span>
        <span style={{ background: "#3b3840", borderRadius: 9, padding: "3px 13px" }}>my-app</span>
        <span style={{ marginLeft: "auto", width: 42, height: 42, borderRadius: 12, background: "#d9634a", display: "grid", placeItems: "center" }}>
          <svg viewBox="0 0 24 24" width="26"><path d="M12 19V5M6 11l6-6 6 6" fill="none" stroke="#fff" strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" /></svg>
        </span>
      </div>
    </div>
  );
};

/** ⌥ ⌘ V, going down together at each of `presses`. */
export const Keys = ({ presses }: { presses: number[] }) => {
  const frame = useCurrentFrame();
  const down = Math.max(...presses.map((p) => interpolate(frame, [p - 3, p, p + 6, p + 10], [0, 1, 1, 0], clamp)));
  return (
    <div style={{ position: "absolute", left: 34, bottom: 30, display: "flex", gap: 11 }}>
      {["⌥", "⌘", "V"].map((k) => (
        <div key={k} style={{
          width: 80, height: 80, borderRadius: 16, display: "grid", placeItems: "center", color: "#22161a", fontSize: 42,
          background: down > 0.5 ? "#ffe9b8" : "linear-gradient(#fff,#f1ecec)",
          translate: `0px ${down * 7}px`,
          boxShadow: `inset 0 -5px 0 rgba(120,90,90,.25), 0 ${8 - down * 7}px 0 rgba(0,0,0,.35)`,
        }}>{k}</div>
      ))}
    </div>
  );
};

/** NinjaClipy Popup: the ninja looks over its top edge. Up from `from` to `to`. */
export const Popup = ({ from, to, shake = false, width, children }: { from: number; to: number; shake?: boolean; width: number; children: ReactNode }) => {
  const frame = useCurrentFrame();
  if (frame < from || frame > to + 5) return null;
  const wobble = shake ? Math.sin((frame - from - 4) * 1.5) * interpolate(frame, [from + 4, from + 18], [9, 0], clamp) : 0;
  return (
    <div style={{
      position: "absolute", right: 34, bottom: 26, width,
      opacity: interpolate(frame, [from, from + 4, to, to + 5], [0, 1, 1, 0], clamp),
      translate: `${wobble}px ${interpolate(frame, [from, from + 9], [16, 0], { ...clamp, easing: out })}px`,
    }}>
      <Img src={staticFile("peek.webp")} style={{ position: "absolute", left: 14, top: -62, width: 112 }} />
      <div style={{ position: "relative", background: "#fff", color: "#22161a", border: "3px solid #d1352a", borderRadius: 20, padding: 11, boxShadow: "0 14px 30px rgba(0,0,0,.3)" }}>{children}</div>
    </div>
  );
};
