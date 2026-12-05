import { defineConfig } from "@playwright/test";

/** `npm run demo`: records the walkthrough video (see scripts/record-demo.mjs). */
export default defineConfig({
  testDir: "tests/demo",
  testMatch: "**/*.spec.ts",
  outputDir: "demo-output/results",
  expect: { timeout: 15_000 },
  workers: 1,
  reporter: "list",
  globalSetup: "./tests/e2e/global-setup.ts",
});
