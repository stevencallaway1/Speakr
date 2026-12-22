import { EXTENSION_ID, MOCK_KEY, expect, test } from "./fixtures";

test("assigns the toolbar shortcut in a new Linux Chromium profile", async ({ worker }) => {
  test.skip(process.platform !== "linux", "Chromium's Linux shortcut assignment");
  const commands = await worker.evaluate(() => chrome.commands.getAll());
  expect(commands.find((command) => command.name === "_execute_action")?.shortcut).toBe("Alt+Shift+Y");
});

test.describe("options page", () => {
  test("saves the voice source, speed and auto-scroll", async ({ context, worker, configure }) => {
    await configure({});
    const page = await context.newPage();
    await page.goto(`chrome-extension://${EXTENSION_ID}/options.html`);
    await expect(page.locator('input[name="engine"][value="browser"]')).toBeChecked();

    await page.locator('input[name="engine"][value="speechify"]').check();
    await page.locator("#rate").fill("1.7");
    await expect(page.locator("#rate-value")).toHaveText("1.7\u00d7");
    await page.locator("#auto-scroll").uncheck();

    await expect
      .poll(() => worker.evaluate(async () => (await chrome.storage.local.get("settings")).settings))
      .toMatchObject({ engine: "speechify", rate: 1.7, autoScroll: false });
  });

  test("checks a Speechify key before saving it and loads its voices", async ({ context, worker, configure }) => {
    await configure({ speechifyKey: null });
    const page = await context.newPage();
    await page.goto(`chrome-extension://${EXTENSION_ID}/options.html`);
    await expect(page.locator("#speechify-status")).toHaveText("No key saved.");

    await page.locator("#speechify-key").fill("sk-wrong");
    await page.locator("#speechify-save").click();
    await expect(page.locator("#speechify-status")).toContainText("Speechify rejected the API key");
    expect(await worker.evaluate(async () => (await chrome.storage.local.get("speechifyKey")).speechifyKey)).toBeUndefined();

    await page.locator("#speechify-key").fill(MOCK_KEY);
    await page.locator("#speechify-save").click();
    await expect(page.locator("#speechify-status")).toHaveText("Key saved. 2 voices available.");
    await expect(page.locator("#speechify-key")).toHaveValue("");
    await expect(page.locator("#speechify-voice option")).toHaveText(["Default voice", "George (en-US, male)", "Lisa (en-GB, female)"]);
    await page.locator("#speechify-voice").selectOption("lisa");
    await page.locator("#speechify-model").selectOption("simba-3.2");
    await expect
      .poll(() => worker.evaluate(async () => (await chrome.storage.local.get("settings")).settings))
      .toMatchObject({ speechifyVoice: "lisa", speechifyModel: "simba-3.2" });

    await page.locator("#speechify-remove").click();
    await expect(page.locator("#speechify-status")).toHaveText("Key removed.");
    expect(await worker.evaluate(async () => (await chrome.storage.local.get("speechifyKey")).speechifyKey)).toBeUndefined();
  });

  test("shows the Speakr app connection and its voices", async ({ context, configure }) => {
    await configure({});
    const page = await context.newPage();
    await page.goto(`chrome-extension://${EXTENSION_ID}/options.html`);
    await expect(page.locator("#speakr-status")).toHaveText("Connected to Speakr 1.3.0");
    await expect(page.locator("#speakr-voice option")).toHaveText(["Default voice", "Heart (US English, female)", "Michael (US English, male)"]);
  });
});
