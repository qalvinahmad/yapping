import sitemap from "@astrojs/sitemap";
import { defineConfig } from "astro/config";

// Vercel sets this to the production domain, without a protocol.
const host = process.env.VERCEL_PROJECT_PRODUCTION_URL;

export default defineConfig({
  site: host ? `https://${host}` : "http://localhost:4321",
  integrations: [sitemap()],
});
