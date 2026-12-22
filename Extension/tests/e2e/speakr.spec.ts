import type { Page } from "@playwright/test";
import { expect, highlighted, player, test, testLog, type HostLog } from "./fixtures";

type Play = { type: "play"; session: string; sentences: string[]; startIndex: number; voiceId?: number; rate?: number; title?: string; launch: boolean };

const plays = (host: HostLog) => host.entries().filter((e): e is Play & Record<string, unknown> => e.type === "play");

/** Reads the article with the Speakr app engine and checks the round trip. */
async function readsWithTheApp(article: Page, host: HostLog) {
  const card = player(article);
  await expect(card).toBeVisible();
  await expect(card.locator(".engine")).toHaveValue("speakr");
  await expect.poll(() => plays(host).length).toBe(1);
  const play = plays(host)[0]!;
  expect(play.sentences).toHaveLength(15);
  expect(play.sentences[0]).toBe("The Quiet Revolution of Reading Aloud");
  expect(play).toMatchObject({ startIndex: 0, voiceId: 12, rate: 1, launch: true });

  await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
  await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("The Quiet Revolution of Reading Aloud");
  // Kokoro gives no word timings: words are estimated from the sentence's duration.
  await expect.poll(() => highlighted(article, "speakr-word")).not.toBe("");
  // The byline can finish between polls. Check that the reader advanced and
  // that the highlight and counter agree on the sentence currently playing.
  await expect.poll(() => card.locator(".count").evaluate((counter, sentences) => {
    const sentenceIndex = Number(counter.textContent?.split("/")[0]?.trim()) - 1;
    const ranges = CSS.highlights.get("speakr-sentence");
    const highlight = ranges ? [...ranges].map((range) => range.toString()).join("|") : "";
    return highlight === sentences[sentenceIndex] ? sentenceIndex : -1;
  }, play.sentences)).toBeGreaterThan(0);
}

test.describe("Speakr app engine (fake native host)", () => {
  test.beforeEach(async ({ configure }) => {
    await configure({ settings: { engine: "speakr", speakrVoice: 12 } });
  });

  test("sends the page's sentences to the app and highlights what it reports", async ({ article, host, clickAction }) => {
    await clickAction();
    await readsWithTheApp(article, host);
    expect(host.entries().find((e) => e.type === "launched")?.origin).toBe("chrome-extension://jiplihbdkoaamkgganhcogapcipmchne/");
    expect(host.entries().find((e) => e.type === "hello")).toMatchObject({ protocol: 1, client: "speakr-extension" });
  });

  test("player controls reach the app", async ({ article, host, clickAction }) => {
    await clickAction();
    const card = player(article);
    const main = card.locator(".main");
    await expect(main).toHaveAttribute("data-state", "playing");
    await expect.poll(() => plays(host).length).toBe(1);
    const session = plays(host)[0]!.session;

    await main.click();
    await expect(main).toHaveAttribute("data-state", "paused");
    await main.click();
    await expect(main).toHaveAttribute("data-state", "playing");
    await card.locator('[data-action="next"]').click();
    await expect.poll(() => host.entries().some((e) => e.type === "seek")).toBe(true);
    await card.locator('[data-action="close"]').click();
    await expect.poll(() => host.entries().map((e) => e.type)).toContain("stop");
    expect(host.entries().filter((e) => "session" in e && e.type !== "play").every((e) => e.session === session)).toBe(true);
    expect(host.entries().map((e) => e.type)).toEqual(expect.arrayContaining(["pause", "resume", "seek", "stop"]));
  });

  test("Read This in the app starts the in-page reader; its pause and stop hotkeys control it", async ({ article, host }) => {
    await expect.poll(() => host.entries().some((e) => e.type === "hello")).toBe(true);
    host.send({ type: "command", id: "c1", name: "read-page" });
    await readsWithTheApp(article, host);
    await expect.poll(() => host.entries().find((e) => e.type === "command-result" && e.id === "c1")).toMatchObject({ handled: true });

    host.send({ type: "command", id: "c2", name: "pause-resume" });
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "paused");
    await expect.poll(() => host.entries().find((e) => e.type === "command-result" && e.id === "c2")).toMatchObject({ handled: true });

    host.send({ type: "command", id: "c4", name: "stop" });
    await expect.poll(() => host.entries().find((e) => e.type === "command-result" && e.id === "c4")).toMatchObject({ handled: true });
    await expect.poll(() => host.entries().map((e) => e.type)).toContain("stop");
    await expect(player(article)).toBeHidden();
  });

  test("Read This on a page the extension can't read tells the app to fall back", async ({ context, host }) => {
    await expect.poll(() => host.entries().some((e) => e.type === "hello")).toBe(true);
    const page = await context.newPage();
    await page.goto("chrome://version");
    await page.bringToFront();
    host.send({ type: "command", id: "c3", name: "read-page" });
    await expect.poll(() => host.entries().find((e) => e.type === "command-result" && e.id === "c3")).toMatchObject({ handled: false });
    expect(plays(host)).toHaveLength(0);
  });

  test("stopping in the app stops the page", async ({ article, host, clickAction }) => {
    await clickAction();
    await expect.poll(() => plays(host).length).toBe(1);
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "playing");
    host.send({ type: "ended", session: plays(host)[0]!.session, reason: "stopped" });
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "idle");
    await expect(player(article).locator(".notice")).toContainText("Stopped in the Speakr app.");
  });

  test("a paused playback failure switches to Chrome voices at the first unread sentence on resume", async ({ article, host, clickAction, worker }) => {
    await clickAction();
    const card = player(article);
    await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
    // The byline is shorter than Playwright's later poll interval, so wait
    // until playback has moved past the title, then pause before failing.
    await expect.poll(async () => Number((await card.locator(".count").innerText()).split("/")[0]?.trim() ?? "0")).toBeGreaterThanOrEqual(2);
    await card.locator(".main").click();
    await expect(card.locator(".main")).toHaveAttribute("data-state", "paused");
    const sentence = await card.locator(".sentence").innerText();
    const count = await card.locator(".count").innerText();
    expect(sentence).not.toBe("");
    const play = plays(host)[0]!;
    const unreadIndex = Number(count.split("/")[0]?.trim());
    host.send({ type: "error", session: play.session, code: "playback-failed", message: "Speakr couldn't generate speech for this page.", index: unreadIndex });
    await expect(card.locator(".notice")).toContainText("Speakr couldn't generate speech for this page. Switching to Chrome voices.");
    await expect(card.locator(".engine")).toHaveValue("browser");
    await expect(card.locator(".sentence")).toHaveText(sentence);
    await expect(card.locator(".count")).toHaveText(count);
    await expect(card.locator(".main")).toHaveAttribute("data-state", "paused");
    expect(await testLog(worker)).toEqual([]);
    await card.locator(".main").click();
    await expect.poll(async () => (await testLog(worker)).find((event) => event.event === "speak")?.text)
      .toBe(play.sentences[unreadIndex]);
  });

  test("reopens a dead host without an options reload and accepts Read This", async ({ article, host }) => {
    const hellos = () => host.entries().filter((entry) => entry.type === "hello");
    await expect.poll(() => hellos().length).toBe(1);
    host.send({ type: "test-exit" });
    await expect.poll(() => hellos().length).toBe(2);
    host.send({ type: "command", id: "after-replacement", name: "read-page" });
    await readsWithTheApp(article, host);
    await expect.poll(() => host.entries().find((entry) => entry.id === "after-replacement"))
      .toMatchObject({ type: "command-result", handled: true });
  });

  test("an explicit Chrome read works without enabling the Mac Read This hotkey", async ({ article, host, configure, clickAction }) => {
    await expect.poll(() => host.entries().some((entry) => entry.type === "hello")).toBe(true);
    await configure({ settings: { speakrLink: false } });
    await expect.poll(() => host.entries().some((entry) => entry.type === "closed")).toBe(true);
    await clickAction();
    await readsWithTheApp(article, host);

    host.send({ type: "command", id: "hotkey-disabled", name: "read-page" });
    await expect.poll(() => host.entries().find((entry) => entry.id === "hotkey-disabled"))
      .toMatchObject({ type: "command-result", handled: false });
  });

  test.describe("without the native host installed", () => {
    test.use({ hostInstalled: false });

    test("says how to set it up and reads with Chrome voices", async ({ article, clickAction }) => {
      await clickAction();
      const card = player(article);
      await expect(card.locator(".notice")).toContainText("Speakr's browser companion isn't set up");
      await expect(card.locator(".notice")).toContainText("Switching to Chrome voices.");
      await expect(card.locator(".engine")).toHaveValue("browser");
      await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("The Quiet Revolution of Reading Aloud");
    });
  });
});

test.describe("Speakr app engine (real speakr-bridge)", () => {
  test.use({ bridge: "real" });

  test.beforeEach(async ({ configure }) => {
    await configure({ settings: { engine: "speakr", speakrVoice: 12 } });
  });

  test("relays the read through speakr-bridge to the app's socket and back", async ({ article, host, clickAction }) => {
    await clickAction();
    await readsWithTheApp(article, host);
    await player(article).locator(".main").click();
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "paused");
    await expect.poll(() => host.entries().map((e) => e.type)).toContain("pause");
  });

  test.describe("with the app not running", () => {
    test.use({ appRunning: false });

    test("speakr-bridge launches the app and delivers the read once it is up", async ({ article, host, clickAction }) => {
      await clickAction();
      await readsWithTheApp(article, host);
      const types = host.entries().map((e) => e.type);
      expect(types.indexOf("app-started")).toBeGreaterThanOrEqual(0);
      expect(types.indexOf("app-started")).toBeLessThan(types.indexOf("play"));
      // The extension's hello is replayed to the app before the queued play.
      expect(types.indexOf("hello")).toBeLessThan(types.indexOf("play"));
    });
  });
});
