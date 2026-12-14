// Renders every platform's app icon and the favicons from assets/icon/*.svg.
//   node tools/icons/build.mjs
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../../", import.meta.url));
// sharp comes with Astro, so it lives in the landing app.
const sharp = createRequire(join(root, "apps/landing/package.json"))("sharp");

const read = (name) => readFileSync(join(root, "assets/icon", name));
const rounded = read("icon.svg");
const square = read("icon-square.svg");
const small = read("icon-small.svg");

const render = (svg, size) => sharp(svg, { density: 144 }).resize(size, size).png().toBuffer();
// The detailed artwork turns to mud below 48 px.
const best = (size) => render(size < 48 ? small : rounded, size);

/** macOS icons keep a transparent margin around the rounded square. */
async function mac(size) {
  const inner = Math.round(size * 0.805);
  const art = await render(size < 48 ? small : rounded, inner);
  const before = Math.floor((size - inner) / 2);
  const after = size - inner - before;
  return sharp(art)
    .extend({ top: before, left: before, bottom: after, right: after, background: "#0000" })
    .png().toBuffer();
}

/** ICO container holding PNG images. */
function ico(images) {
  const header = Buffer.alloc(6 + 16 * images.length);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(images.length, 4);
  let offset = header.length;
  images.forEach(({ size, png }, i) => {
    const at = 6 + 16 * i;
    header.writeUInt8(size % 256, at); // 0 means 256
    header.writeUInt8(size % 256, at + 1);
    header.writeUInt16LE(1, at + 4);
    header.writeUInt16LE(32, at + 6);
    header.writeUInt32LE(png.length, at + 8);
    header.writeUInt32LE(offset, at + 12);
    offset += png.length;
  });
  return Buffer.concat([header, ...images.map(({ png }) => png)]);
}

function save(path, data) {
  mkdirSync(dirname(join(root, path)), { recursive: true });
  writeFileSync(join(root, path), data);
  console.log(path);
}
const icoOf = async (sizes) =>
  ico(await Promise.all(sizes.map(async (size) => ({ size, png: await best(size) }))));

// Web: landing page and web app
for (const app of ["apps/landing/public", "apps/web/public"]) {
  save(`${app}/favicon.ico`, await icoOf([16, 32, 48]));
  save(`${app}/favicon.svg`, small);
  save(`${app}/apple-touch-icon.png`, await render(square, 180));
  save(`${app}/icon-192.png`, await render(rounded, 192));
  save(`${app}/icon-512.png`, await render(rounded, 512));
}

// Windows
save("apps/flutter_app/windows/runner/resources/app_icon.ico", await icoOf([16, 24, 32, 48, 64, 128, 256]));

// macOS (Flutter and Swift)
for (const size of [16, 32, 64, 128, 256, 512, 1024]) {
  save(`apps/flutter_app/macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_${size}.png`, await mac(size));
}
const apple = "apps/apple/Shared/Assets.xcassets";
const images = [];
for (const points of [16, 32, 128, 256, 512]) {
  for (const scale of [1, 2]) {
    const filename = `mac-${points}@${scale}x.png`;
    save(`${apple}/AppIcon.appiconset/${filename}`, await mac(points * scale));
    images.push({ filename, idiom: "mac", scale: `${scale}x`, size: `${points}x${points}` });
  }
}
// iOS: square and opaque, the system rounds it
const opaque = await sharp(await render(square, 1024)).flatten({ background: "#0d4a63" }).png().toBuffer();
save(`${apple}/AppIcon.appiconset/ios-1024.png`, opaque);
images.push({ filename: "ios-1024.png", idiom: "universal", platform: "ios", size: "1024x1024" });
const info = { author: "xcode", version: 1 };
save(`${apple}/Contents.json`, JSON.stringify({ info }, null, 2) + "\n");
save(`${apple}/AppIcon.appiconset/Contents.json`, JSON.stringify({ images, info }, null, 2) + "\n");

// Flutter iOS: replace each existing size
const ios = "apps/flutter_app/ios/Runner/Assets.xcassets/AppIcon.appiconset";
for (const { filename, size, scale } of JSON.parse(readFileSync(join(root, ios, "Contents.json"))).images) {
  if (!filename) continue;
  const pixels = Math.round(parseFloat(size) * parseFloat(scale ?? "1"));
  save(`${ios}/${filename}`, await sharp(opaque).resize(pixels, pixels).png().toBuffer());
}

// Flutter Android launcher
for (const [density, size] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  save(`apps/flutter_app/android/app/src/main/res/mipmap-${density}/ic_launcher.png`, await render(rounded, size));
}

// React Native
const bars = Buffer.from(square.toString().replace(/<rect width="1024" height="1024" fill="url\(#sky\)"\/>.*?(?=<g fill="#fff">)/s, ""));
const foreground = async (size) => {
  const art = await render(bars, Math.round(size * 0.6));
  const pad = Math.round(size * 0.2);
  return sharp(art).extend({ top: pad, left: pad, bottom: pad, right: pad, background: "#0000" })
    .resize(size, size).png().toBuffer();
};
const background = Buffer.from(square.toString().replace(/<g fill="#06283a".*?<\/g>(<g fill="#fff">.*?<\/g>)/s, ""));
const mobile = "apps/mobile/assets";
save(`${mobile}/icon.png`, opaque);
save(`${mobile}/favicon.png`, await best(48));
save(`${mobile}/splash-icon.png`, await render(rounded, 1024));
save(`${mobile}/android-icon-background.png`, await render(background, 512));
save(`${mobile}/android-icon-foreground.png`, await foreground(512));
save(`${mobile}/android-icon-monochrome.png`, await foreground(432));
