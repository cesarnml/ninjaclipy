import { existsSync } from "node:fs";
import { Config } from "@remotion/cli/config";

// The site has the fonts, the ninja and the sample screenshots already.
Config.setPublicDir("../site");
Config.setEntryPoint("src/index.ts");
Config.setOverwriteOutput(true);
// The Chrome that's already here, if it is: Remotion's own is a slow download.
const chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
if (existsSync(chrome)) {
  Config.setBrowserExecutable(chrome);
  Config.setChromeMode("chrome-for-testing");
}
