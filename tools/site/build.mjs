// Builds the public site: the landing page, with the web app under /app/.
//   node tools/site/build.mjs            → apps/landing/dist
import { execFileSync } from "node:child_process";
import { cpSync } from "node:fs";
import { fileURLToPath } from "node:url";

const cwd = fileURLToPath(new URL("../../", import.meta.url));
// Set SITE_URL to the full public address when the site lives in a subfolder.
const base = new URL(process.env.SITE_URL ?? "http://localhost/").pathname.replace(/\/$/, "");
const npm = (...args) => execFileSync("npm", args, { cwd, stdio: "inherit" });

npm("run", "build", "-w", "@yapping/core");
npm("run", "build", "-w", "yapping-web", "--", `--base=${base}/app/`);
npm("run", "build", "-w", "yapping-landing");
cpSync(`${cwd}apps/web/dist`, `${cwd}apps/landing/dist/app`, { recursive: true });
