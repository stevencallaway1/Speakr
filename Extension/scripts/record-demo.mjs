// Records the Speakr for Chrome walkthrough to demo-output/speakr-for-chrome.webm
// (or the path given as the first argument). Needs the test build's browser
// (`npx playwright install chromium`) and speakr-bridge built in the repo root
// (`swift build --product speakr-bridge`). Set SPEAKR_E2E_HEADED=1 to watch.
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, readdirSync, rmSync, statSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const output = resolve(process.argv[2] ?? join(root, "demo-output", "speakr-for-chrome.webm"));
const results = join(root, "demo-output", "results");
rmSync(results, { recursive: true, force: true });

execFileSync("npx", ["playwright", "test", "-c", "playwright.demo.config.ts"], {
  cwd: root,
  stdio: "inherit",
  env: { ...process.env, SPEAKR_E2E_VIDEO: "1" },
});

function find(dir) {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) {
      const found = find(path);
      if (found) return found;
    } else if (name.endsWith(".webm")) {
      return path;
    }
  }
  return null;
}

const video = find(results);
if (!video) throw new Error(`No video recorded under ${results}`);
mkdirSync(dirname(output), { recursive: true });
copyFileSync(video, output);
console.log(`Demo video: ${output}`);
