// Checks the built public site (npm run build:site) in a real Chrome.
import assert from "node:assert/strict";
import { createReadStream, existsSync, statSync } from "node:fs";
import { createServer } from "node:http";
import { extname, join, normalize } from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";

const dist = fileURLToPath(new URL("../apps/landing/dist/", import.meta.url));
const types = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".svg": "image/svg+xml",
  ".webp": "image/webp", ".mp4": "video/mp4", ".json": "application/json", ".png": "image/png",
};
// The same SITE_URL as the build, so the test serves the site from its subfolder.
const prefix = new URL(process.env.SITE_URL ?? "http://x/").pathname.replace(/\/$/, "");
let server, browser, base;

before(async () => {
  server = createServer((request, response) => {
    const { pathname } = new URL(request.url, "http://x");
    if (!pathname.startsWith(`${prefix}/`)) return response.writeHead(404).end();
    let file = join(dist, normalize(pathname.slice(prefix.length)));
    if (existsSync(file) && statSync(file).isDirectory()) file = join(file, "index.html");
    if (!existsSync(file)) return response.writeHead(404).end();
    response.writeHead(200, { "content-type": types[extname(file)] ?? "application/octet-stream" });
    createReadStream(file).pipe(response);
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  base = `http://127.0.0.1:${server.address().port}${prefix}`;
  browser = await chromium.launch({ channel: "chrome" });
});
after(async () => {
  await browser?.close();
  server?.closeAllConnections();
  server?.close();
});

async function open(path = "/", options = {}) {
  const page = await browser.newPage(options);
  const problems = [];
  page.on("pageerror", (error) => problems.push(error.message));
  page.on("response", (r) => r.status() >= 400 && problems.push(`${r.status()} ${r.url()}`));
  await page.goto(base + path, { waitUntil: "load" });
  return { page, problems };
}
/** Waveform state: two readings differ only while the animation runs. */
const bars = (page) => page.locator("[data-bar]").evaluateAll((all) => all.map((bar) => bar.style.transform).join());

test("the page loads cleanly and its links point somewhere", async () => {
  const { page, problems } = await open();
  await page.waitForTimeout(500);
  assert.deepEqual(problems, []);
  const hrefs = await page.locator("a[href]").evaluateAll((all) => all.map((a) => a.getAttribute("href")));
  for (const href of hrefs.filter((h) => h.startsWith("#"))) {
    assert.equal(await page.locator(href).count(), 1, href);
  }
  for (const file of ["favicon.ico", "favicon.svg", "apple-touch-icon.png", "og.jpg", "site.webmanifest", "robots.txt", "sitemap-index.xml"]) {
    assert.ok(existsSync(join(dist, file)), file);
  }
});

test("the animation runs, and the button pauses and resumes it", async () => {
  const { page } = await open();
  const moving = async () => {
    const first = await bars(page);
    await page.waitForTimeout(250);
    return first !== (await bars(page));
  };
  assert.equal(await moving(), true);
  await page.getByRole("button", { name: "Pause animation" }).click();
  assert.equal(await moving(), false);
  await page.getByRole("button", { name: "Play animation" }).click();
  assert.equal(await moving(), true);
});

test("reduced motion starts paused and leaves the videos alone", async () => {
  const { page } = await open("/", { reducedMotion: "reduce" });
  await page.getByRole("button", { name: "Play animation" }).waitFor();
  await page.locator("#demo video").scrollIntoViewIfNeeded();
  await page.waitForTimeout(400);
  assert.equal(await page.locator("#demo video").evaluate((video) => video.paused), true);
});

test("the still ribbon shows without WebGL", async () => {
  const page = await browser.newPage();
  await page.addInitScript(() => { HTMLCanvasElement.prototype.getContext = () => null; });
  await page.goto(`${base}/`);
  assert.equal(await page.locator(".still").isVisible(), true);
});

test("example tabs work with mouse and keyboard", async () => {
  const { page } = await open();
  await page.getByRole("tab", { name: "Campur bahasa" }).click();
  await page.getByText("Meeting sama Dina", { exact: true }).waitFor();
  await page.keyboard.press("ArrowLeft");
  await page.getByText("Send the report to Sarah", { exact: true }).waitFor();
});

test("nothing overflows on small screens", async () => {
  for (const width of [320, 390, 768, 1024]) {
    const { page } = await open("/", { viewport: { width, height: 800 } });
    const extra = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    assert.ok(extra <= 0, `${extra}px too wide at ${width}px`);
    await page.close();
  }
});

test("the web app runs under /app/", async () => {
  const { page, problems } = await open("/");
  await page.getByRole("link", { name: "Try it in your browser" }).click();
  await page.waitForURL("**/app/");
  await page.locator("#root button").first().waitFor();
  assert.deepEqual(problems, []);
});
