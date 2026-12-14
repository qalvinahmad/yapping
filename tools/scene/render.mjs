// Renders tools/scene/scene.html into the landing page's two hero layers.
//   node tools/scene/render.mjs          (needs Chrome)
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";

const sharp = createRequire(new URL("../../apps/landing/package.json", import.meta.url))("sharp");
const out = (name) => fileURLToPath(new URL(`../../apps/landing/public/scene/${name}`, import.meta.url));
const browser = await chromium.launch({ channel: "chrome", args: ["--use-angle=metal"] });
const page = await browser.newPage();
await page.goto(new URL("scene.html", import.meta.url).href);
for (const [name, draw, quality] of [["sky", "drawSky", 82], ["hill", "drawHill", 80]]) {
  const url = await page.evaluate((fn) => window[fn](), draw);
  const png = Buffer.from(url.split(",")[1], "base64");
  for (const width of [2560, 1280]) {
    const info = await sharp(png).resize(width).webp({ quality, alphaQuality: 90, smartSubsample: true }).toFile(out(`${name}-${width}.webp`));
    console.log(`${name}-${width}.webp ${(info.size / 1024).toFixed(0)} KB`);
  }
}
await browser.close();
