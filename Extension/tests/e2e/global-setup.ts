import { execFileSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));

/** Builds the test flavour of the extension (silent engine and test hooks). */
export default function globalSetup(): void {
  if (process.env.SPEAKR_E2E_SKIP_BUILD) return;
  execFileSync(process.execPath, [join(here, "..", "..", "scripts", "build.mjs"), "--test"], { stdio: "inherit" });
}
