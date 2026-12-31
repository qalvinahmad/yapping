import sitemap from "@astrojs/sitemap";
import { defineConfig } from "astro/config";

// Vercel sets this to the production domain, without a protocol.
const host = process.env.VERCEL_PROJECT_PRODUCTION_URL;
// SITE_URL is the full public address, for hosts that serve the site from a subfolder.
const site = new URL(process.env.SITE_URL ?? (host ? `https://${host}` : "http://localhost:4321"));

export default defineConfig({
  site: site.origin,
  base: site.pathname,
  integrations: [sitemap()],
});
