import { expect, highlighted, player, test, testLog } from "./fixtures";

test.describe("in-page reader (Chrome voices engine)", () => {
  test("reads the article from the top with sentence and word highlighting", async ({ article, worker, clickAction }) => {
    expect(await clickAction()).toBe(true);
    const card = player(article);
    await expect(card).toBeVisible();
    await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("The Quiet Revolution of Reading Aloud");
    await expect.poll(() => highlighted(article, "speakr-word")).not.toBe("");
    await expect.poll(async () => (await testLog(worker)).filter((e) => e.event === "speak").length).toBeGreaterThanOrEqual(2);
    const spoken = (await testLog(worker)).filter((e) => e.event === "speak").map((e) => e.text);
    expect(spoken[0]).toBe("The Quiet Revolution of Reading Aloud");
    expect(spoken[1]).toBe("By Ada Example.");
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("By Ada Example.");
  });

  test("never reads navigation, sidebars, footers, code or hidden text", async ({ article, worker, clickAction, configure }) => {
    await configure({ settings: { rate: 4.5 } });
    await clickAction();
    await expect(player(article).locator(".count")).toContainText("/ 15", { timeout: 15_000 });
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "idle", { timeout: 30_000 });
    const spoken = (await testLog(worker)).filter((e) => e.event === "speak").map((e) => e.text ?? "");
    expect(spoken).toHaveLength(15);
    expect(spoken.at(-1)).toBe("That is the whole idea.");
    const all = spoken.join(" ");
    for (const banned of ["Subscribe", "Related posts", "Copyright", "console.log", "Hidden text", "Breadcrumb", "Technology"]) {
      expect(all).not.toContain(banned);
    }
  });

  test("reads only the selection when text is selected", async ({ article, worker, clickAction }) => {
    await article.evaluate(() => {
      const p = document.getElementById("third")!;
      const range = document.createRange();
      range.selectNodeContents(p);
      getSelection()!.removeAllRanges();
      getSelection()!.addRange(range);
    });
    await clickAction();
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "idle", { timeout: 20_000 });
    const spoken = (await testLog(worker)).filter((e) => e.event === "speak").map((e) => e.text);
    expect(spoken).toEqual([
      "Seeing each word as it is spoken keeps attention anchored.",
      "It also makes it easy to jump back when a thought wanders.",
    ]);
  });

  test("player controls: pause, resume, next, previous, speed and close", async ({ article, worker, clickAction, configure }) => {
    // Slowest speed, so sentences don't advance on their own mid-assertion.
    await configure({ settings: { rate: 0.5 } });
    await clickAction();
    const card = player(article);
    const main = card.locator(".main");
    await expect(main).toHaveAttribute("data-state", "playing");

    await main.click();
    await expect(main).toHaveAttribute("data-state", "paused");
    await main.click();
    await expect(main).toHaveAttribute("data-state", "playing");

    await card.locator('[data-action="next"]').click();
    await card.locator('[data-action="next"]').click();
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("Published March 4.");
    await expect(card.locator(".count")).toHaveText("3 / 15");
    await card.locator('[data-action="previous"]').click();
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("By Ada Example.");

    await card.locator('[data-action="faster"]').click();
    await card.locator('[data-action="faster"]').click();
    await expect(card.locator(".rate")).toHaveText("0.7\u00d7");
    await expect.poll(async () => (await testLog(worker)).at(-1)?.rate).toBe(0.7);
    const stored = await worker.evaluate(async () => ((await chrome.storage.local.get("settings")).settings as { rate: number }).rate);
    expect(stored).toBe(0.7);

    await card.locator('[data-action="close"]').click();
    await expect(article.locator("#speakr-player-host")).toHaveCount(0);
    expect(await highlighted(article, "speakr-sentence")).toBe("");
  });

  test("Alt+click jumps to the clicked sentence", async ({ article, clickAction }) => {
    await clickAction();
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "playing");
    await article.locator("#last").click({ modifiers: ["Alt"] });
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("That is the whole idea.");
  });

  test("clicking the toolbar button again pauses and resumes", async ({ article, clickAction }) => {
    await clickAction();
    const main = player(article).locator(".main");
    await expect(main).toHaveAttribute("data-state", "playing");
    await clickAction();
    await expect(main).toHaveAttribute("data-state", "paused");
    await clickAction();
    await expect(main).toHaveAttribute("data-state", "playing");
  });

  test("restricted pages get a badge instead of an error", async ({ context, worker, clickAction }) => {
    const page = await context.newPage();
    await page.goto("chrome://version");
    await page.bringToFront();
    expect(await clickAction()).toBe(false);
    const badge = await worker.evaluate(async () => {
      const [tab] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
      return chrome.action.getBadgeText({ tabId: tab!.id! });
    });
    expect(badge).toBe("!");
  });
});
