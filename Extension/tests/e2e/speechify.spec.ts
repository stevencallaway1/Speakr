import { MOCK_KEY, expect, highlighted, player, test, testLog } from "./fixtures";

test.describe("Speechify engine (mock API)", () => {
  test("reads with Speechify audio and highlights words from speech marks", async ({ article, server, configure, clickAction }) => {
    await configure({ settings: { engine: "speechify" }, speechifyKey: MOCK_KEY });
    await clickAction();
    const card = player(article);
    await expect(card.locator(".engine")).toHaveValue("speechify");
    await expect(card.locator(".main")).toHaveAttribute("data-state", "playing");
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("The Quiet Revolution of Reading Aloud");
    await expect.poll(() => highlighted(article, "speakr-word")).toMatch(/^(The|Quiet|Revolution|of|Reading|Aloud)$/);

    const first = server.speech[0]!;
    expect(first).toMatchObject({
      input: "The Quiet Revolution of Reading Aloud",
      voice_id: "george",
      model: "simba-3.5",
      audio_format: "mp3",
      authorization: `Bearer ${MOCK_KEY}`,
    });
    // The next sentences are fetched ahead of time.
    await expect.poll(() => server.speech.map((r) => r.input)).toEqual(
      expect.arrayContaining(["By Ada Example.", "Published March 4."]),
    );
    // Audio ends and the reader moves on.
    await expect.poll(() => highlighted(article, "speakr-sentence"), { timeout: 15_000 }).toBe("By Ada Example.");
  });

  test("uses the chosen voice and model", async ({ article, server, configure, clickAction }) => {
    await configure({ settings: { engine: "speechify", speechifyVoice: "lisa", speechifyModel: "simba-3.2" }, speechifyKey: MOCK_KEY });
    await clickAction();
    await expect(player(article).locator(".main")).toHaveAttribute("data-state", "playing");
    expect(server.speech[0]).toMatchObject({ voice_id: "lisa", model: "simba-3.2" });
  });

  test("without a key it says so and reads with Chrome voices", async ({ article, worker, configure, clickAction }) => {
    await configure({ settings: { engine: "speechify" }, speechifyKey: null });
    await clickAction();
    const card = player(article);
    await expect(card.locator(".notice")).toContainText("No Speechify API key is saved. Using Chrome voices instead.");
    await expect(card.locator(".engine")).toHaveValue("browser");
    await expect.poll(async () => (await testLog(worker)).some((e) => e.event === "speak")).toBe(true);
  });

  test("a quota error switches to Chrome voices mid-page", async ({ article, worker, server, configure, clickAction }) => {
    await configure({ settings: { engine: "speechify" }, speechifyKey: MOCK_KEY });
    server.failWith = 402;
    await clickAction();
    const card = player(article);
    await expect(card.locator(".notice")).toContainText("out of characters");
    await expect(card.locator(".notice")).toContainText("Switching to Chrome voices.");
    await expect(card.locator(".engine")).toHaveValue("browser");
    await expect.poll(async () => (await testLog(worker)).find((e) => e.event === "speak")?.text).toBe("The Quiet Revolution of Reading Aloud");
  });

  test("a rejected key is reported clearly", async ({ article, configure, clickAction }) => {
    await configure({ settings: { engine: "speechify" }, speechifyKey: "sk-wrong" });
    await clickAction();
    await expect(player(article).locator(".notice")).toContainText("Speechify rejected the API key");
  });

  test("switching engine from the player restarts at the current sentence", async ({ article, server, configure, clickAction }) => {
    await configure({ settings: { rate: 0.5 }, speechifyKey: MOCK_KEY });
    await clickAction();
    const card = player(article);
    await card.locator('[data-action="next"]').click();
    await expect.poll(() => highlighted(article, "speakr-sentence")).toBe("By Ada Example.");
    await card.locator(".engine").selectOption("speechify");
    await expect.poll(() => server.speech.map((r) => r.input)).toContain("By Ada Example.");
    expect(server.speech.map((r) => r.input)).not.toContain("The Quiet Revolution of Reading Aloud");
    await expect(card.locator(".engine")).toHaveValue("speechify");
    await expect.poll(() => highlighted(article, "speakr-word")).toMatch(/^(By|Ada|Example)$/);
  });
});
