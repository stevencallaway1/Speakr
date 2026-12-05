// Builds the unpacked extension into dist/ (or dist-test/ with --test, which
// compiles in the silent timing engine and test hooks used by Playwright).
import * as esbuild from "esbuild";
import { cp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { makeIconPng } from "./icons.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const args = new Set(process.argv.slice(2));
const testBuild = args.has("--test");
const watch = args.has("--watch");
const outdir = join(root, testBuild ? "dist-test" : "dist");

const entryPoints = {
  "service-worker": "src/background/service-worker.ts",
  content: "src/content/content.ts",
  offscreen: "src/offscreen/offscreen.ts",
  options: "src/options/options.ts",
};

async function copyStatic() {
  await cp(join(root, "static"), outdir, { recursive: true });
  await mkdir(join(outdir, "icons"), { recursive: true });
  for (const size of [16, 32, 48, 128]) {
    await writeFile(join(outdir, "icons", `icon${size}.png`), makeIconPng(size));
  }
  if (testBuild) {
    // Playwright cannot click the toolbar button, so there is no activeTab
    // grant; the test build gets the site access a user can grant in options.
    const manifestPath = join(outdir, "manifest.json");
    const manifest = JSON.parse(await readFile(manifestPath, "utf8"));
    manifest.host_permissions = [...manifest.host_permissions, "<all_urls>"];
    await writeFile(manifestPath, JSON.stringify(manifest, null, 2));
  }
}

const options = {
  absWorkingDir: root,
  entryPoints,
  outdir,
  bundle: true,
  format: "esm",
  target: "chrome116",
  sourcemap: testBuild ? "inline" : false,
  minify: false,
  legalComments: "none",
  define: { __TEST_HOOKS__: testBuild ? "true" : "false" },
  logLevel: "info",
};

await rm(outdir, { recursive: true, force: true });
await mkdir(outdir, { recursive: true });
await copyStatic();

// Content scripts injected with chrome.scripting run as classic scripts, so
// that entry is bundled as an IIFE.
const { content, ...moduleEntries } = entryPoints;
const builds = [
  { ...options, entryPoints: moduleEntries },
  { ...options, entryPoints: { content }, format: "iife" },
];

if (watch) {
  for (const build of builds) {
    const ctx = await esbuild.context(build);
    await ctx.watch();
  }
  console.log(`Watching; output in ${outdir}`);
} else {
  for (const build of builds) await esbuild.build(build);
  console.log(`Built ${testBuild ? "test " : ""}extension in ${outdir}`);
}
