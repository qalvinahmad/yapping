// Records docs/media/web-demo.gif and the web screenshots: the real web app in
// Chrome, fed by tools/mock-ai (scripted transcripts and LLM replies).
//   npm run build && node tools/demo/record-web.mjs     (needs Chrome, ffmpeg)
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";
import { preview } from "vite";

import { createMockAi } from "../mock-ai/server.mjs";

const AI = "http://127.0.0.1:8092/v1";
const media = fileURLToPath(new URL("../../docs/media/", import.meta.url));
const frames = mkdtempSync(join(tmpdir(), "yapping-demo-"));
const ai = createMockAi().listen(8092, "127.0.0.1");
const web = await preview({
  root: fileURLToPath(new URL("../../apps/web", import.meta.url)),
  preview: { port: 4176, strictPort: true },
});
const browser = await chromium.launch({
  channel: "chrome",
  args: ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream"],
});
const context = await browser.newContext({
  viewport: { width: 720, height: 720 },
  deviceScaleFactor: 2,
  permissions: ["microphone", "clipboard-read", "clipboard-write"],
});
const page = await context.newPage();
await page.goto("http://localhost:4176");
await page.evaluate((AI) => localStorage.setItem("yapping.settings.v1", JSON.stringify({
  provider: "local-server", localServerUrl: AI, llmBaseUrl: AI, llmCleanup: true, captureEnabled: true,
  memoryEnabled: true, commandsEnabled: true, translateEnabled: true, translateTargetLanguage: "Indonesian",
})), AI);
await page.reload();

// One page operation at a time: overlapping screenshots or reloads hang.
let queue = Promise.resolve();
const exclusive = (task) => (queue = queue.then(task));

const list = [];
let recording = true;
const recorder = (async () => {
  while (recording) {
    const at = Date.now();
    const file = join(frames, `${String(list.length).padStart(4, "0")}.png`);
    await exclusive(() => page.screenshot({ path: file }));
    list.push({ file, at });
    await page.waitForTimeout(Math.max(0, 80 - (Date.now() - at)));
  }
})();

const wait = (ms) => page.waitForTimeout(ms);
const shot = (name) => exclusive(() => page.screenshot({ path: join(media, name) }));
async function dictate(done) {
  await page.getByLabel("Start recording").click();
  await wait(1400);
  await page.getByLabel("Stop recording").click();
  await page.getByRole("status").filter({ hasText: done }).waitFor();
}

await wait(600);
await dictate("captured");
await wait(2600);
await shot("web-capture.png");
await page.evaluate(async () => {
  const set = (patch) => localStorage.setItem("yapping.settings.v1",
    JSON.stringify({ ...JSON.parse(localStorage.getItem("yapping.settings.v1")), ...patch }));
  set({ translateTargetLanguage: "English" });
});
await exclusive(() => page.reload());
await dictate("captured");
await wait(2800);
await shot("web-memory.png");
await dictate("Task added");
await wait(1500);
await dictate("result(s)");
await wait(2200);
await shot("web-command.png");
recording = false;
await recorder;
await page.getByLabel("Settings").click();
await page.setViewportSize({ width: 720, height: 900 });
await shot("web-settings.png");
await browser.close();
await web.close();
ai.close();

writeFileSync(join(frames, "list.txt"), list.map(({ file, at }, i) =>
  `file '${file}'\nduration ${(((list[i + 1]?.at ?? at + 1000) - at) / 1000).toFixed(3)}`).join("\n"));
execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", join(frames, "list.txt"),
  "-vf", "fps=12,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=none:diff_mode=rectangle",
  join(media, "web-demo.gif")]);
rmSync(frames, { recursive: true });
console.log(`web-demo.gif from ${list.length} frames`);
