import { test as base, chromium, expect, type BrowserContext, type Page, type Worker } from "@playwright/test";
import { spawn, type ChildProcess } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { MOCK_KEY, startServer, type MockServer } from "./server";

const here = dirname(fileURLToPath(import.meta.url));

export const EXTENSION_ID = "jiplihbdkoaamkgganhcogapcipmchne";
const root = join(here, "..", "..");
const extensionPath = join(root, process.env.SPEAKR_E2E_DIST ?? "dist-test");
/** The real native host, built with `swift build --product speakr-bridge`. */
export const BRIDGE_BINARY = process.env.SPEAKR_E2E_BRIDGE ?? join(root, "..", ".build", "debug", "speakr-bridge");

export interface HostLog {
  path: string;
  /** Every message the extension sent to the native host. */
  entries(): Array<Record<string, unknown> & { type: string }>;
  /** Makes the fake host (acting as the Speakr app) send a message. */
  send(message: Record<string, unknown>): void;
  /** The app's socket, when the real speakr-bridge is in use. */
  socket: string;
}

interface Options {
  /** Whether the Speakr native host is registered with Chrome. */
  hostInstalled: boolean;
  /**
   * "fake": a Node stand-in for speakr-bridge and the app together.
   * "real": the real speakr-bridge binary relaying to a Node stand-in for the
   * app on its Unix socket.
   */
  bridge: "fake" | "real";
  /** With the real bridge: whether the app is already running, or must be launched by the bridge. */
  appRunning: boolean;
}

interface Fixtures {
  context: BrowserContext;
  worker: Worker;
  server: MockServer;
  host: HostLog;
  /** The fixture article, opened in a tab. */
  article: Page;
  /** Puts settings and the Speechify key in extension storage. */
  configure(options: { settings?: Record<string, unknown>; speechifyKey?: string | null }): Promise<void>;
  /** Clicks the toolbar button (Playwright cannot reach browser chrome). */
  clickAction(command?: Record<string, unknown>): Promise<boolean>;
}

/**
 * Registers the fake native host. On Linux, Chrome reads user-level host
 * manifests from `<user data dir>/NativeMessagingHosts`.
 */
function installHost(userDataDir: string, host: HostLog, bridge: Options["bridge"]): void {
  const launcher = join(userDataDir, "..", `speakr-bridge-${bridge}-${process.pid}.sh`);
  if (bridge === "fake") {
    const hostPath = join(here, "fake-host.mjs");
    writeFileSync(launcher, `#!/bin/sh\nSPEAKR_FAKE_HOST_LOG='${host.path}' exec '${process.execPath}' '${hostPath}' "$@"\n`);
  } else {
    // What `open -b com.speakr.app` does on a Mac: start the app, detached.
    const launchApp = `'${process.execPath}' '${join(here, "fake-app-socket.mjs")}' >>'${host.path}.app.out' 2>&1 &`;
    writeFileSync(
      launcher,
      [
        "#!/bin/sh",
        `export SPEAKR_FAKE_HOST_LOG='${host.path}'`,
        `export SPEAKR_BRIDGE_SOCKET='${host.socket}'`,
        `export SPEAKR_BRIDGE_LAUNCH="${launchApp.replace(/"/g, '\\"')}"`,
        `exec '${BRIDGE_BINARY}' "$@" 2>>'${host.path}.bridge.err'`,
        "",
      ].join("\n"),
    );
  }
  chmodSync(launcher, 0o755);
  const manifest = {
    name: "com.speakr.bridge",
    description: "Speakr browser companion (test double)",
    path: launcher,
    type: "stdio",
    allowed_origins: [`chrome-extension://${EXTENSION_ID}/`],
  };
  const dir = join(userDataDir, "NativeMessagingHosts");
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, "com.speakr.bridge.json"), JSON.stringify(manifest, null, 2));
}

export const test = base.extend<Fixtures & Options>({
  server: async ({}, use) => {
    const server = await startServer(join(here, "fixtures"));
    await use(server);
    await server.close();
  },

  host: async ({}, use) => {
    const dir = mkdtempSync(join(tmpdir(), "speakr-host-"));
    const path = join(dir, "host.log");
    await use({
      path,
      socket: join(dir, "b.sock"),
      entries: () =>
        existsSync(path)
          ? readFileSync(path, "utf8").split("\n").filter(Boolean).map((l) => JSON.parse(l))
          : [],
      send: (message) => writeFileSync(`${path}.cmd`, JSON.stringify(message) + "\n", { flag: "a" }),
    });
  },

  hostInstalled: [true, { option: true }],
  bridge: ["fake", { option: true }],
  appRunning: [true, { option: true }],

  context: async ({ host, hostInstalled, bridge, appRunning }, use, testInfo) => {
    if (bridge === "real" && !existsSync(BRIDGE_BINARY)) {
      throw new Error(`speakr-bridge not found at ${BRIDGE_BINARY}; run \`swift build --product speakr-bridge\` in the repo root or set SPEAKR_E2E_BRIDGE`);
    }
    const userDataDir = join(mkdtempSync(join(tmpdir(), "speakr-profile-")), "profile");
    mkdirSync(userDataDir);
    if (hostInstalled) installHost(userDataDir, host, bridge);
    let app: ChildProcess | undefined;
    if (bridge === "real" && appRunning) {
      app = spawn(process.execPath, [join(here, "fake-app-socket.mjs")], {
        env: { ...process.env, SPEAKR_FAKE_HOST_LOG: host.path, SPEAKR_BRIDGE_SOCKET: host.socket },
        stdio: "ignore",
      });
      await expect.poll(() => existsSync(host.socket)).toBe(true);
    }
    const recordDir = process.env.SPEAKR_E2E_VIDEO ? join(testInfo.outputDir, "video") : undefined;
    const viewport = { width: 1280, height: 800 };
    const context = await chromium.launchPersistentContext(userDataDir, {
      channel: "chromium",
      headless: process.env.SPEAKR_E2E_HEADED ? false : true,
      viewport,
      args: [`--disable-extensions-except=${extensionPath}`, `--load-extension=${extensionPath}`, "--autoplay-policy=no-user-gesture-required"],
      ...(recordDir ? { recordVideo: { dir: recordDir, size: viewport } } : {}),
    });
    await use(context);
    await context.close();
    app?.kill();
  },

  worker: async ({ context }, use) => {
    let [worker] = context.serviceWorkers();
    worker ??= await context.waitForEvent("serviceworker");
    expect(worker.url()).toBe(`chrome-extension://${EXTENSION_ID}/service-worker.js`);
    await use(worker);
  },

  configure: async ({ worker, server }, use) => {
    await use(async ({ settings, speechifyKey }) => {
      await worker.evaluate(
        async ({ settings, speechifyKey, baseUrl }) => {
          const current = (await chrome.storage.local.get("settings")).settings ?? {};
          const update: Record<string, unknown> = { speechifyBaseUrl: baseUrl };
          if (settings) update.settings = { ...current, ...settings };
          if (speechifyKey !== undefined) {
            if (speechifyKey === null) await chrome.storage.local.remove("speechifyKey");
            else update.speechifyKey = speechifyKey;
          }
          await chrome.storage.local.set(update);
        },
        { settings, speechifyKey, baseUrl: server.url },
      );
    });
  },

  clickAction: async ({ worker }, use) => {
    await use(async (command = { type: "toggle" }) =>
      worker.evaluate(
        (command) => (globalThis as unknown as { __speakrTest: { commandActiveTab(c: unknown): Promise<boolean> } }).__speakrTest.commandActiveTab(command),
        command,
      ),
    );
  },

  article: async ({ context, server, worker }, use) => {
    void worker;
    const page = context.pages()[0] ?? (await context.newPage());
    await page.goto(`${server.url}/article.html`);
    await page.bringToFront();
    await use(page);
  },
});

export { expect, MOCK_KEY };

/** The reader's floating player (in an open shadow root). */
export const player = (page: Page) => page.locator("#speakr-player-host .card");

export async function testLog(worker: Worker): Promise<Array<{ event: string; text?: string; rate?: number }>> {
  return worker.evaluate(() => (globalThis as unknown as { __speakrTest: { testLog: Array<{ event: string; text?: string; rate?: number }> } }).__speakrTest.testLog.slice());
}

/** Text currently painted with a CSS custom highlight in the page. */
export async function highlighted(page: Page, name: "speakr-sentence" | "speakr-word"): Promise<string> {
  return page.evaluate((name) => {
    const h = CSS.highlights.get(name);
    if (!h) return "";
    return [...h].map((r) => r.toString()).join("|");
  }, name);
}
