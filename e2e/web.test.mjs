// End-to-end test of the web app in real Chrome: fake microphone, mock AI.
//   npm run test:e2e
import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";
import { preview } from "vite";

import { createMockAi } from "../tools/mock-ai/server.mjs";

const AI = "http://127.0.0.1:8091";
const APP = "http://localhost:4174";
let ai, web, browser, page;

before(async () => {
  ai = createMockAi().listen(8091, "127.0.0.1");
  web = await preview({
    root: fileURLToPath(new URL("../apps/web", import.meta.url)),
    preview: { port: 4174, strictPort: true },
  });
  browser = await chromium.launch({
    channel: "chrome",
    args: ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream"],
  });
  const context = await browser.newContext({ permissions: ["microphone", "clipboard-read", "clipboard-write"] });
  page = await context.newPage();
  page.setDefaultTimeout(10_000);
  await page.goto(APP);
});

after(async () => {
  await browser?.close();
  await web?.close();
  ai?.close();
});

const script = (body) => fetch(`${AI}/script`, { method: "POST", body: JSON.stringify(body) });
const status = (text) => page.getByRole("status").filter({ hasText: text }).waitFor();
const item = (title) => page.locator(".inbox-item").filter({ has: page.locator(".inbox-title", { hasText: title }) });

async function dictate() {
  await page.getByLabel("Start recording").click();
  await page.waitForTimeout(400);
  await page.getByLabel("Stop recording").click();
}

async function configure(settings) {
  await page.evaluate((s) => localStorage.setItem("yapping.settings.v1", JSON.stringify(s)), {
    provider: "local-server", localServerUrl: `${AI}/v1`, llmBaseUrl: `${AI}/v1`, ...settings,
  });
  await page.reload();
}

test("a cloud provider without a key cannot record", async () => {
  await page.getByLabel("Settings").click();
  await page.getByLabel("Provider").selectOption("groq");
  assert.equal(await page.getByLabel("Start recording").isDisabled(), true);
  await page.getByPlaceholder("gsk_…").fill("test-key");
  assert.equal(await page.getByLabel("Start recording").isDisabled(), false);
});

test("dictation: filler words removed, copied, saved to history", async () => {
  await configure({});
  await script({ next: 0 });
  await dictate();
  await status("Copied to clipboard");
  const text = await page.locator(".result p").first().textContent();
  assert.match(text, /^send the portfolio report/i);
  assert.doesNotMatch(text, /\b(um|uh)\b/);
  assert.equal(await page.evaluate(() => navigator.clipboard.readText()), text);
  assert.equal(await page.locator(".history-item").count(), 1);
});

test("Escape cancels without transcribing", async () => {
  await page.getByLabel("Start recording").click();
  await status("Recording");
  await page.keyboard.press("Escape");
  await status("Click to dictate");
  assert.equal(await page.locator(".history-item").count(), 1);
});

test("cleanup, translation, capture and actions", async () => {
  await configure({ llmCleanup: true, captureEnabled: true, translateEnabled: true, translateTargetLanguage: "Indonesian", memoryEnabled: true });
  await script({ next: 0 });
  await dictate();
  await status("2 item(s) captured");
  assert.match(await page.locator(".result p").first().textContent(), /^Kirim laporan portofolio/);
  assert.match(await page.locator(".translation-original").textContent(), /Original: Send the portfolio report to Sarah/);
  const task = item("Send the portfolio report");
  assert.match(await task.textContent(), /due: tomorrow at 3 pm/);
  await task.getByText("Email").waitFor();
  const download = page.waitForEvent("download");
  await task.getByText("Add reminder").click();
  assert.equal((await download).suggestedFilename(), "Send the portfolio report.ics");
});

test("memory links related items", async () => {
  await dictate();
  await status("1 item(s) captured");
  await item("Demo pet tracker app").getByText("Related: Pet tracker app").waitFor();
  await item("Demo pet tracker app").getByText("Add to calendar").waitFor();
});

test("voice commands: add task, search, summarize", async () => {
  await configure({ commandsEnabled: true });
  await script({ next: 2 });
  await dictate();
  await status("Task added: buy coffee");
  await item("buy coffee").waitFor();
  await dictate();
  await status('2 result(s) for "pet tracker"');
  assert.equal(await page.locator(".inbox-item").count(), 2);
  await page.getByText("Clear search").click();
  assert.equal(await page.locator(".inbox-item").count(), 4);
  await dictate();
  await status("Summary ready");
  await page.getByText("a pet tracker app is taking shape").waitFor();
});

test("inbox: done, delete, and it survives a reload", async () => {
  await item("buy coffee").getByLabel("Mark as done").click();
  await item("buy coffee").getByLabel("Mark as not done").waitFor();
  await item("Pet tracker app").last().getByLabel("Delete item").click();
  await page.waitForFunction(() => document.querySelectorAll(".inbox-item").length === 3);
  await page.reload();
  await item("buy coffee").getByLabel("Mark as not done").waitFor();
  assert.equal(await page.locator(".inbox-item").count(), 3);
});

test("a provider error is shown and recording works again", async () => {
  await script({ failing: true });
  await dictate();
  await page.locator(".error").waitFor();
  await script({ failing: false });
  assert.equal(await page.getByLabel("Start recording").isDisabled(), false);
});
