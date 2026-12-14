// Builds the public site: the landing page, with the web app under /app/.
//   node tools/site/build.mjs            → apps/landing/dist
import { execFileSync } from "node:child_process";
import { cpSync } from "node:fs";
import { fileURLToPath } from "node:url";

const cwd = fileURLToPath(new URL("../../", import.meta.url));
const npm = (...args) => execFileSync("npm", args, { cwd, stdio: "inherit" });

npm("run", "build", "-w", "@yapping/core");
npm("run", "build", "-w", "yapping-web", "--", "--base=/app/");
npm("run", "build", "-w", "yapping-landing");
cpSync(`${cwd}apps/web/dist`, `${cwd}apps/landing/dist/app`, { recursive: true });
