import type { APIRoute } from "astro";
import { asset } from "../links";

export const GET: APIRoute = ({ site }) =>
  new Response(`User-agent: *\nAllow: /\n\nSitemap: ${new URL(asset("sitemap-index.xml"), site)}\n`);
