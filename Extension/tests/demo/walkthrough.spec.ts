import type { Locator, Page } from "@playwright/test";
import { EXTENSION_ID, MOCK_KEY, expect, highlighted, player, test } from "../e2e/fixtures";

// A narrated walkthrough of Speakr for Chrome, recorded by
// `npm run demo` (scripts/record-demo.mjs). The "Speakr app" part runs through
// the real speakr-bridge to a stand-in for the Mac app.
test.use({ bridge: "real" });
test.setTimeout(180_000);

/** A cursor that follows the mouse (Playwright's own isn't recorded) and a caption bar. */
function overlay() {
  const install = () => {
    if (document.getElementById("demo-cursor")) return;
    const style = document.createElement("style");
    style.textContent = `
      #demo-cursor { position: fixed; z-index: 2147483647; width: 22px; height: 22px; margin: -11px 0 0 -11px;
        border-radius: 50%; background: rgba(255, 196, 0, .55); border: 2px solid #1d1b2f; pointer-events: none;
        transition: transform .12s ease; left: -40px; top: -40px; }
      #demo-cursor.down { transform: scale(.7); background: rgba(255, 120, 0, .8); }
      #demo-caption { position: fixed; z-index: 2147483646; left: 50%; top: 18px; transform: translateX(-50%);
        max-width: 900px; padding: 10px 18px; border-radius: 10px; background: rgba(29, 27, 47, .92); color: #fff;
        font: 600 17px/1.35 -apple-system, "Segoe UI", sans-serif; pointer-events: none; text-align: center; }
      #demo-caption:empty { display: none; }`;
    document.documentElement.append(style);
    const cursor = document.createElement("div");
    cursor.id = "demo-cursor";
    const caption = document.createElement("div");
    caption.id = "demo-caption";
    document.documentElement.append(cursor, caption);
    addEventListener("mousemove", (e) => {
      cursor.style.left = `${e.clientX}px`;
      cursor.style.top = `${e.clientY}px`;
    }, true);
    addEventListener("mousedown", () => cursor.classList.add("down"), true);
    addEventListener("mouseup", () => cursor.classList.remove("down"), true);
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", install);
  else install();
}

const caption = (page: Page, text: string) =>
  page.evaluate((text) => {
    const el = document.getElementById("demo-caption");
    if (el) el.textContent = text;
  }, text);

async function moveTo(page: Page, target: Locator | { x: number; y: number }) {
  let point = target as { x: number; y: number };
  if ("boundingBox" in target) {
    const box = await target.boundingBox();
    if (!box) throw new Error("target not visible");
    point = { x: box.x + box.width / 2, y: box.y + box.height / 2 };
  }
  await page.mouse.move(point.x, point.y, { steps: 18 });
  await page.waitForTimeout(250);
  return point;
}

async function click(page: Page, target: Locator, modifiers: Array<"Alt"> = []) {
  const { x, y } = await moveTo(page, target);
  for (const key of modifiers) await page.keyboard.down(key);
  await page.mouse.click(x, y);
  for (const key of modifiers) await page.keyboard.up(key);
  await page.waitForTimeout(400);
}

test("Speakr for Chrome walkthrough", async ({ context, server, configure, clickAction }) => {
  await configure({ settings: { engine: "browser", rate: 1 }, speechifyKey: MOCK_KEY });
  await context.addInitScript(overlay);
  const page = context.pages()[0] ?? (await context.newPage());
  await page.goto(`${server.url}/article.html`);
  await page.mouse.move(640, 400);
  await caption(page, "Speakr for Chrome: click the toolbar button (or press Alt+Shift+R) to read the page aloud");
  await moveTo(page, { x: 1250, y: 12 });
  await page.waitForTimeout(800);
  await clickAction();
  const card = player(page);
  await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
  await caption(page, "Only the article is read (no menus, sidebars or code); the sentence and word are highlighted as they are spoken");
  await expect.poll(() => highlighted(page, "speakr-word")).not.toBe("");
  await page.waitForTimeout(4500);

  await caption(page, "Pause, resume, skip and change speed from the player");
  await click(page, card.locator('[data-action="playPause"]'));
  await page.waitForTimeout(900);
  await click(page, card.locator('[data-action="playPause"]'));
  await click(page, card.locator('[data-action="next"]'));
  await click(page, card.locator('[data-action="faster"]'));
  await click(page, card.locator('[data-action="faster"]'));
  await page.waitForTimeout(2500);

  await caption(page, "Alt+click any sentence to jump straight to it");
  await click(page, page.locator("#third"), ["Alt"]);
  await expect.poll(() => highlighted(page, "speakr-sentence")).toContain("Seeing each word");
  await page.waitForTimeout(2500);

  await caption(page, "Switch to Speechify voices with your own API key: words highlight from Speechify's speech marks");
  await moveTo(page, card.locator(".engine"));
  await card.locator(".engine").selectOption("speechify");
  await expect(card.locator(".engine")).toHaveValue("speechify");
  await expect.poll(() => server.speech.length).toBeGreaterThan(0);
  await page.waitForTimeout(5000);

  await caption(page, "Or read with the Speakr Mac app's local Kokoro voices: offline, through the speakr-bridge native host");
  await click(page, page.locator("#second"), ["Alt"]);
  await moveTo(page, card.locator(".engine"));
  await card.locator(".engine").selectOption("speakr");
  await expect(card.locator(".engine")).toHaveValue("speakr");
  await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
  await expect.poll(() => highlighted(page, "speakr-sentence")).toContain("People with dyslexia");
  await page.waitForTimeout(5000);

  await caption(page, "Close the player when you're done");
  await click(page, card.locator('[data-action="close"]'));
  await page.waitForTimeout(800);

  await page.goto(`chrome-extension://${EXTENSION_ID}/options.html`);
  await page.mouse.move(640, 300);
  await caption(page, "Options: pick the voice source and voice, check a Speechify key, and see the Speakr app connection");
  await expect(page.locator("#speakr-status")).toHaveText("Connected to Speakr 1.3.0");
  await moveTo(page, page.locator('input[name="engine"][value="speakr"]'));
  await page.waitForTimeout(1200);
  await moveTo(page, page.locator("#speakr-status"));
  await page.waitForTimeout(2500);
  await caption(page, "");
  await page.waitForTimeout(500);
});
