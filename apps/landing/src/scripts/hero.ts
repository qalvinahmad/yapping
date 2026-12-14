import { createRibbon } from "./ribbon";

const STAGES = [
  { name: "recording", seconds: 6 },
  { name: "transcribing", seconds: 1.6 },
  { name: "done", seconds: 4 },
] as const;
const CYCLE = STAGES.reduce((sum, stage) => sum + stage.seconds, 0);

const find = <T extends Element>(selector: string) => document.querySelector<T>(selector)!;
const hero = find<HTMLElement>("[data-hero]");
const canvas = find<HTMLCanvasElement>("[data-ribbon]");
const pill = find<HTMLElement>("[data-pill]");
const timer = find<HTMLElement>("[data-timer]");
const toggle = find<HTMLButtonElement>("[data-motion]");
const bars = [...pill.querySelectorAll<HTMLElement>("[data-bar]")];

const ribbon = createRibbon(canvas);
if (ribbon) hero.dataset.live = "";

const reduced = matchMedia("(prefers-reduced-motion: reduce)");
let playing = !reduced.matches;
let visible = true;
let frame = 0;
let last = 0;
// Start on a composed frame rather than at zero.
let clock = 2.4;
let energy = 0.6;

function render(delta: number) {
  let at = clock % CYCLE;
  let stage: (typeof STAGES)[number] = STAGES[0];
  for (stage of STAGES) {
    if (at < stage.seconds) break;
    at -= stage.seconds;
  }
  if (pill.dataset.stage !== stage.name) pill.dataset.stage = stage.name;

  const speaking = stage.name === "recording";
  if (speaking) {
    timer.textContent = `0:0${Math.floor(at)}`;
    bars.forEach((bar, i) => {
      const level =
        0.5 + 0.3 * Math.sin(clock * 7.1 + i * 1.3) + 0.2 * Math.sin(clock * 11.3 + i * 2.7);
      bar.style.transform = `scaleY(${(0.18 + 0.82 * level * level).toFixed(3)})`;
    });
  }
  // Ease towards the target so the ribbon swells instead of jumping.
  energy += ((speaking ? 1 : 0) - energy) * (1 - Math.exp(-delta * 0.9));
  ribbon?.draw(clock + 20, energy);
}

function tick(now: number) {
  const delta = Math.min(0.05, (now - last) / 1000);
  last = now;
  clock += delta;
  render(delta);
  frame = requestAnimationFrame(tick);
}

function update() {
  cancelAnimationFrame(frame);
  toggle.setAttribute("aria-label", playing ? "Pause animation" : "Play animation");
  toggle.dataset.playing = String(playing);
  if (playing && visible && !document.hidden) {
    last = performance.now();
    frame = requestAnimationFrame(tick);
  }
}

toggle.addEventListener("click", () => {
  playing = !playing;
  update();
});
reduced.addEventListener("change", () => {
  playing = !reduced.matches;
  update();
});
document.addEventListener("visibilitychange", update);
addEventListener("resize", () => render(0));
new IntersectionObserver(([entry]) => {
  visible = entry.isIntersecting;
  update();
}).observe(hero);

render(0);
update();
