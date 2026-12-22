import { localBrowserVoice } from "../background/engines/browser-engine";
import type { OptionsRequest, VoiceOption } from "../shared/messages";
import { DEFAULT_SETTINGS, STORAGE, clampRate, normalizeSettings, type EngineId, type Settings } from "../shared/settings";

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;

const els = {
  engines: [...document.querySelectorAll<HTMLInputElement>('input[name="engine"]')],
  browserVoice: $<HTMLSelectElement>("browser-voice"),
  browserPreview: $<HTMLButtonElement>("browser-preview"),
  speakrStatus: $("speakr-status"),
  speakrVoice: $<HTMLSelectElement>("speakr-voice"),
  speakrRefresh: $<HTMLButtonElement>("speakr-refresh"),
  speakrLink: $<HTMLInputElement>("speakr-link"),
  siteAccess: $<HTMLInputElement>("site-access"),
  speechifyKey: $<HTMLInputElement>("speechify-key"),
  speechifySave: $<HTMLButtonElement>("speechify-save"),
  speechifyRemove: $<HTMLButtonElement>("speechify-remove"),
  speechifyStatus: $("speechify-status"),
  speechifyModel: $<HTMLSelectElement>("speechify-model"),
  speechifyVoice: $<HTMLSelectElement>("speechify-voice"),
  rate: $<HTMLInputElement>("rate"),
  rateValue: $<HTMLOutputElement>("rate-value"),
  autoScroll: $<HTMLInputElement>("auto-scroll"),
};

let settings: Settings = { ...DEFAULT_SETTINGS };
const ALL_SITES = { origins: ["<all_urls>"] };

async function save(patch: Partial<Settings>): Promise<void> {
  settings = normalizeSettings({ ...settings, ...patch });
  await chrome.storage.local.set({ [STORAGE.settings]: settings });
}

function ask<T>(request: OptionsRequest): Promise<T & { ok: boolean; error?: string }> {
  return chrome.runtime.sendMessage(request);
}

function setStatus(el: HTMLElement, text: string, tone: "ok" | "bad" | "" = ""): void {
  el.textContent = text;
  el.className = `status ${tone}`;
}

function fillVoices(select: HTMLSelectElement, voices: VoiceOption[], selected: string | null, defaultLabel: string): void {
  select.replaceChildren(new Option(defaultLabel, ""));
  for (const v of voices) select.add(new Option(v.label, v.id, false, v.id === selected));
  if (selected && !voices.some((v) => v.id === selected)) select.add(new Option(`${selected} (saved)`, selected, false, true));
}

async function loadVoices(engine: EngineId): Promise<void> {
  const target = { browser: els.browserVoice, speakr: els.speakrVoice, speechify: els.speechifyVoice }[engine];
  const selected = engine === "browser" ? settings.browserVoice : engine === "speechify" ? settings.speechifyVoice : settings.speakrVoice?.toString() ?? null;
  const res = await ask<{ voices?: VoiceOption[] }>({ type: "options:voices", engine }).catch(() => null);
  const voices = res?.ok ? (res.voices ?? []) : [];
  const availableSelection = engine !== "browser" || voices.some((v) => v.id === selected) ? selected : null;
  fillVoices(target, voices, availableSelection, engine === "browser" && voices.length === 0
    ? "No offline Chrome voice available" : "Default voice");
  if (engine === "browser") els.browserPreview.disabled = voices.length === 0;
}

async function refreshSpeakr(): Promise<void> {
  setStatus(els.speakrStatus, "Checking\u2026");
  const res = await ask<{ status: string; message: string }>({ type: "options:speakr-status" }).catch(() => null);
  if (!res?.ok) {
    setStatus(els.speakrStatus, "Couldn't check the Speakr app.", "bad");
    return;
  }
  setStatus(els.speakrStatus, res.message, res.status === "connected" ? "ok" : "bad");
  if (res.status === "connected") await loadVoices("speakr");
}

async function refreshSpeechify(): Promise<void> {
  const stored = await chrome.storage.local.get(STORAGE.speechifyKey);
  const saved = stored[STORAGE.speechifyKey];
  const hasKey = typeof saved === "string" && saved.length > 0;
  els.speechifyKey.value = "";
  els.speechifyKey.placeholder = hasKey ? "A key is saved. Paste a new one to replace it." : "Paste your Speechify API key";
  els.speechifyRemove.disabled = !hasKey;
  if (hasKey) await loadVoices("speechify");
  else fillVoices(els.speechifyVoice, [], null, "Save a key to load voices");
  if (!els.speechifyStatus.textContent) setStatus(els.speechifyStatus, hasKey ? "A key is saved." : "No key saved.", hasKey ? "ok" : "");
}

async function init(): Promise<void> {
  const stored = await chrome.storage.local.get(STORAGE.settings);
  settings = normalizeSettings(stored[STORAGE.settings]);
  for (const radio of els.engines) radio.checked = radio.value === settings.engine;
  els.speechifyModel.value = settings.speechifyModel;
  els.rate.value = String(settings.rate);
  els.rateValue.textContent = `${settings.rate.toFixed(1)}\u00d7`;
  els.autoScroll.checked = settings.autoScroll;
  els.speakrLink.checked = settings.speakrLink;
  els.siteAccess.checked = await chrome.permissions.contains(ALL_SITES);

  for (const radio of els.engines) {
    radio.addEventListener("change", () => radio.checked && void save({ engine: radio.value as EngineId }));
  }
  els.browserVoice.addEventListener("change", () => void save({ browserVoice: els.browserVoice.value || null }));
  els.browserPreview.addEventListener("click", async () => {
    const voice = await localBrowserVoice(els.browserVoice.value || null);
    if (voice) {
      await chrome.tts.speak("This is how Speakr will sound in Chrome.", {
        voiceName: voice.voiceName,
        extensionId: voice.extensionId,
        rate: settings.rate,
      });
    }
  });
  els.speakrVoice.addEventListener("change", () =>
    void save({ speakrVoice: els.speakrVoice.value === "" ? null : Number(els.speakrVoice.value) }),
  );
  els.speakrRefresh.addEventListener("click", () => void refreshSpeakr());
  els.speakrLink.addEventListener("change", async () => {
    await save({ speakrLink: els.speakrLink.checked });
    await refreshSpeakr();
  });
  els.siteAccess.addEventListener("change", async () => {
    const granted = els.siteAccess.checked
      ? await chrome.permissions.request(ALL_SITES)
      : !(await chrome.permissions.remove(ALL_SITES));
    els.siteAccess.checked = granted;
  });
  els.speechifySave.addEventListener("click", async () => {
    const key = els.speechifyKey.value.trim();
    if (!key) {
      setStatus(els.speechifyStatus, "Paste a key first.", "bad");
      return;
    }
    setStatus(els.speechifyStatus, "Checking the key with Speechify\u2026");
    const res = await ask<{ count: number; sample: string | null }>({ type: "options:test-speechify-key", key }).catch(
      (err: unknown) => ({ ok: false, error: String(err), count: 0, sample: null }),
    );
    if (!res.ok) {
      setStatus(els.speechifyStatus, res.error ?? "Speechify rejected the key.", "bad");
      return;
    }
    await chrome.storage.local.set({ [STORAGE.speechifyKey]: key });
    setStatus(els.speechifyStatus, `Key saved. ${res.count} voices available.`, "ok");
    await refreshSpeechify();
  });
  els.speechifyRemove.addEventListener("click", async () => {
    await chrome.storage.local.remove(STORAGE.speechifyKey);
    setStatus(els.speechifyStatus, "Key removed.");
    await refreshSpeechify();
  });
  els.speechifyModel.addEventListener("change", () => void save({ speechifyModel: els.speechifyModel.value as Settings["speechifyModel"] }));
  els.speechifyVoice.addEventListener("change", () => void save({ speechifyVoice: els.speechifyVoice.value || null }));
  els.rate.addEventListener("input", () => {
    const rate = clampRate(Number(els.rate.value));
    els.rateValue.textContent = `${rate.toFixed(1)}\u00d7`;
  });
  els.rate.addEventListener("change", () => void save({ rate: clampRate(Number(els.rate.value)) }));
  els.autoScroll.addEventListener("change", () => void save({ autoScroll: els.autoScroll.checked }));

  await Promise.all([loadVoices("browser"), refreshSpeakr(), refreshSpeechify()]);
}

void init();
