import { loadFont } from "@remotion/fonts";
import { Composition, staticFile } from "remotion";
import { DragAndDrop } from "./DragAndDrop";
import { Paste } from "./Paste";

for (const weight of ["500", "700", "800"]) {
  loadFont({ family: "Red Hat Display", url: staticFile(`rhd-${weight}.woff2`), weight });
}

/** The two videos on the welcome screen. Drawn at twice the size they're shown at. */
export const Root = () => (
  <>
    <Composition id="DragAndDrop" component={DragAndDrop} width={680} height={424} fps={30} durationInFrames={210} />
    <Composition id="Paste" component={Paste} width={680} height={424} fps={30} durationInFrames={210} />
  </>
);
