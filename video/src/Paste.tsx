import { Ground, Keys, MessageBox, Popup } from "./parts";

const PRESS = 24, AGAIN = 116;

/** One press attaches all three. A second one adds nothing: they're already there. */
export const Paste = () => (
  <Ground color="#b8291f">
    <MessageBox lands={PRESS + 6} />
    <Keys presses={[PRESS, AGAIN]} />
    <Popup from={PRESS + 16} to={PRESS + 66} width={296}><Words>Pasted 3 shots</Words></Popup>
    <Popup from={AGAIN + 5} to={194} width={296} shake><Words>Already in your prompt</Words></Popup>
  </Ground>
);

const Words = ({ children }: { children: string }) => <div style={{ fontWeight: 700, fontSize: 25, padding: "11px 0", textAlign: "center", whiteSpace: "nowrap" }}>{children}</div>;
