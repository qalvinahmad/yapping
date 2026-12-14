// Captures stills from the running landing page: the ribbon fallback and the social image.
//   npm run dev:landing      then      node tools/scene/stills.mjs
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";

const sharp = createRequire(new URL("../../apps/landing/package.json", import.meta.url))("sharp");
const out = (name) => fileURLToPath(new URL(`../../apps/landing/public/${name}`, import.meta.url));
const browser = await chromium.launch({ channel: "chrome", args: ["--use-angle=metal"] });
// Reduced motion holds the animation on its first, composed frame.
const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, reducedMotion: "reduce" });
await page.goto("http://localhost:4321/", { waitUntil: "networkidle" });

// Drawing and reading in one task: WebGL clears its buffer afterwards.
const ribbon = await page.evaluate(() => {
  dispatchEvent(new Event("resize"));
  return document.querySelector("[data-ribbon]").toDataURL("image/png");
});
await sharp(Buffer.from(ribbon.split(",")[1], "base64"))
  .resize(1280).webp({ quality: 80 }).toFile(out("scene/ribbon.webp"));

await page.setViewportSize({ width: 1200, height: 630 });
await page.addStyleTag({
  content: `.nav nav, .nav .button, .actions, .badge, .foot, astro-dev-toolbar { display: none !important; }
    .hero { min-height: 630px !important; } .nav { padding-top: 2.5rem !important; }
    .brand { font-size: 1.8rem !important; } .brand img { width: 46px; height: 46px; }
    .stage { grid-template-columns: minmax(0, 1fr) auto !important; padding-top: 4rem !important; }
    h1 { font-size: 5.2rem !important; white-space: nowrap; } .words { width: 0; }
    .lead { width: 31rem; font-size: 1.45rem !important; } .pill { margin-top: -7.6rem; }`,
});
await page.waitForTimeout(300);
await sharp(await page.screenshot()).jpeg({ quality: 88, mozjpeg: true }).toFile(out("og.jpg"));
await browser.close();
