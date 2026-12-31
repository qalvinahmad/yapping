# Landing page

The public site, built with [Astro](https://astro.build). The web app is served from the same
site under `/app/`.

```bash
npm install                # from the repo root
npm run dev:landing        # http://localhost:4321, landing page only
npm run test:site          # builds everything and tests it in Chrome
```

## The hero

Three layers are stacked: sky, rainbow ribbon, hillside. Because the ribbon sits between two
images, it passes behind the person.

- **Ribbon**: a WebGL fragment shader, [`src/scripts/ribbon.ts`](src/scripts/ribbon.ts). It
  swells while the pill is recording. It stops when off screen or in a hidden tab, starts
  paused for visitors who prefer reduced motion, and falls back to a still image without WebGL.
- **Sky and hillside**: drawn in code by [`tools/scene/scene.html`](../../tools/scene/scene.html).
  Run `npm run scene` after changing it.
- **Still ribbon and social image**: with the dev server running, run
  `node tools/scene/stills.mjs`.

## Icons

`npm run icons` renders the favicons and every app's icon from [`assets/icon`](../../assets/icon).

## Deployment

[`pages.yml`](../../.github/workflows/pages.yml) runs `npm run build:site` and deploys `apps/landing/dist` to
GitHub Pages on every push to `main`. `SITE_URL` sets the public address, including the subfolder.
[`vercel.json`](../../vercel.json) builds the same site for Vercel.
