import type { FromApp } from "../shared/bridge";
import { PAGE_PORT, type OptionsRequest, type PageToWorker, type TabCommand, type WorkerToPage } from "../shared/messages";
import {
  DEFAULT_SETTINGS,
  SPEECHIFY_DEFAULT_BASE_URL,
  STORAGE,
  normalizeSettings,
  type EngineId,
  type Settings,
} from "../shared/settings";
import { createBrowserEngine } from "./engines/browser-engine";
import { SpeakrEngine, unavailableMessage } from "./engines/speakr-engine";
import { SpeechifyClient, createSpeechifyEngine, pickDefaultVoice, voiceLabel } from "./engines/speechify-engine";
import { createTestEngine, testLog } from "./engines/test-engine";
import type { VoiceEngine } from "./engines/types";
import { NativeLink } from "./native-link";
import { OffscreenAudio } from "./offscreen-client";
import { Reader, type PageLink } from "./reader";

let settings: Settings = { ...DEFAULT_SETTINGS };
const settingsLoaded = chrome.storage.local.get(STORAGE.settings).then((stored) => {
  settings = normalizeSettings(stored[STORAGE.settings]);
  link.setEnabled(settings.speakrLink);
});

// The Speechify key is only ever read here, never by pages or content scripts.
chrome.storage.local.setAccessLevel?.({ accessLevel: "TRUSTED_CONTEXTS" }).catch(() => {});

chrome.storage.onChanged.addListener((changes, area) => {
  const change = changes[STORAGE.settings];
  if (area !== "local" || !change) return;
  const previousLink = settings.speakrLink;
  settings = normalizeSettings(change.newValue);
  if (settings.speakrLink !== previousLink) link.setEnabled(settings.speakrLink);
});

function saveSettings(patch: Partial<Settings>): void {
  settings = normalizeSettings({ ...settings, ...patch });
  void chrome.storage.local.set({ [STORAGE.settings]: settings });
}

async function speechifyKey(): Promise<string | null> {
  const stored = await chrome.storage.local.get(STORAGE.speechifyKey);
  const key = stored[STORAGE.speechifyKey];
  return typeof key === "string" && key.trim() ? key.trim() : null;
}

async function speechifyBaseUrl(): Promise<string> {
  const stored = await chrome.storage.local.get(STORAGE.speechifyBaseUrl);
  const url = stored[STORAGE.speechifyBaseUrl];
  return typeof url === "string" && url ? url : SPEECHIFY_DEFAULT_BASE_URL;
}

const speechifyConfig = { key: speechifyKey, baseUrl: speechifyBaseUrl, model: () => settings.speechifyModel };
const link = new NativeLink(chrome.runtime.getManifest().version);
const audio = new OffscreenAudio();
const engines: Record<EngineId, VoiceEngine> = {
  browser: __TEST_HOOKS__ ? createTestEngine() : createBrowserEngine(),
  speakr: new SpeakrEngine(link),
  speechify: createSpeechifyEngine(speechifyConfig, audio),
};

const reader = new Reader({
  engines,
  settings: () => settings,
  saveSettings,
  async unavailableReason(engine) {
    if (engine === "speechify" && !(await speechifyKey())) {
      return "No Speechify API key is saved.";
    }
    if (engine === "speakr" && link.status === "not-installed") {
      return unavailableMessage("not-installed");
    }
    return null;
  },
});

// MARK: Pages

chrome.runtime.onConnect.addListener((port) => {
  if (port.name !== PAGE_PORT) return;
  const page: PageLink = {
    post(message: WorkerToPage) {
      try {
        port.postMessage(message);
      } catch {
        // The page is gone; onDisconnect cleans up.
      }
    },
  };
  port.onMessage.addListener(async (message: PageToWorker) => {
    await settingsLoaded;
    await reader.handle(page, message);
  });
  port.onDisconnect.addListener(() => reader.pageGone(page));
});

const RESTRICTED = /^(chrome|chrome-extension|edge|about|devtools|view-source):|^https:\/\/chromewebstore\.google\.com|^https:\/\/chrome\.google\.com\/webstore/;

/** Sends a command to the tab's reader, injecting it first if needed. */
async function sendToTab(tab: chrome.tabs.Tab | undefined, command: TabCommand): Promise<boolean> {
  if (!tab?.id || (tab.url && RESTRICTED.test(tab.url))) {
    await flagUnreadable(tab?.id);
    return false;
  }
  const tabId = tab.id;
  try {
    await chrome.tabs.sendMessage(tabId, command);
    return true;
  } catch {
    // No reader in this page yet.
  }
  try {
    await chrome.scripting.insertCSS({ target: { tabId }, files: ["highlight.css"] });
    await chrome.scripting.executeScript({ target: { tabId }, files: ["content.js"] });
    await chrome.tabs.sendMessage(tabId, command);
    return true;
  } catch (err) {
    console.warn("Speakr could not read this tab:", err);
    await flagUnreadable(tabId);
    return false;
  }
}

async function flagUnreadable(tabId: number | undefined): Promise<void> {
  if (tabId === undefined) return;
  await chrome.action.setBadgeBackgroundColor({ tabId, color: "#b3261e" }).catch(() => {});
  await chrome.action.setBadgeText({ tabId, text: "!" }).catch(() => {});
  await chrome.action.setTitle({ tabId, title: "Speakr can't read this page" }).catch(() => {});
  setTimeout(() => {
    void chrome.action.setBadgeText({ tabId, text: "" }).catch(() => {});
    void chrome.action.setTitle({ tabId, title: "Read this page aloud (Alt+Shift+R)" }).catch(() => {});
  }, 4000);
}

async function activeTab(): Promise<chrome.tabs.Tab | undefined> {
  const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  return tab;
}

chrome.action.onClicked.addListener((tab) => void sendToTab(tab, { type: "toggle" }));

chrome.commands.onCommand.addListener(async (command) => {
  if (command === "stop-reading") {
    const tab = await activeTab();
    if (tab?.id) await chrome.tabs.sendMessage(tab.id, { type: "stop" } satisfies TabCommand).catch(() => reader.stop());
  }
});

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({ id: "speakr-read-selection", title: "Read selection aloud", contexts: ["selection"] });
    chrome.contextMenus.create({ id: "speakr-read-page", title: "Read this page aloud", contexts: ["page"] });
  });
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  const scope = info.menuItemId === "speakr-read-selection" ? "selection" : "page";
  void sendToTab(tab, { type: "read", scope });
});

// MARK: The Speakr app

link.onMessage(async (message: FromApp) => {
  if (message.type !== "command") return;
  await settingsLoaded;
  let handled = false;
  if (message.name === "read-page") {
    const tab = await activeTab();
    // Without a click there is no activeTab grant, so this only works on
    // pages already showing the reader or with optional site access granted.
    handled = await sendToTab(tab, { type: "toggle" });
  } else if (message.name === "pause-resume") {
    handled = reader.togglePause();
  } else if (message.name === "stop") {
    handled = reader.active !== null;
    reader.stop();
  }
  link.send({ type: "command-result", id: message.id, handled });
});

// MARK: Options page

chrome.runtime.onMessage.addListener((message: OptionsRequest, _sender, sendResponse) => {
  if (typeof message?.type !== "string" || !message.type.startsWith("options:")) return;
  void handleOptions(message).then(sendResponse, (err: unknown) =>
    sendResponse({ ok: false, error: err instanceof Error ? err.message : String(err) }),
  );
  return true;
});

async function handleOptions(message: OptionsRequest): Promise<unknown> {
  await settingsLoaded;
  switch (message.type) {
    case "options:voices":
      return { ok: true, voices: await engines[message.engine].listVoices() };
    case "options:test-speechify-key": {
      const client = new SpeechifyClient(speechifyConfig);
      const voices = await client.listVoices(message.key);
      const first = pickDefaultVoice(voices);
      const sample = voices.find((v) => v.id === first);
      return { ok: true, count: voices.length, sample: sample ? voiceLabel(sample) : null };
    }
    case "options:speakr-status": {
      if (settings.speakrLink) link.connect();
      const hello = link.status === "connecting" ? await link.ready(2500) : link.hello;
      return {
        ok: true,
        status: link.status,
        message: link.status === "connected" ? `Connected to ${hello?.app ?? "Speakr"} ${hello?.version ?? ""}`.trim() : unavailableMessage(link.status),
      };
    }
  }
}

if (__TEST_HOOKS__) {
  (globalThis as Record<string, unknown>).__speakrTest = {
    testLog,
    reader,
    link,
    settings: () => settings,
    /** Stands in for the toolbar button, which Playwright cannot click. */
    async commandActiveTab(command: TabCommand) {
      return sendToTab(await activeTab(), command);
    },
  };
}
