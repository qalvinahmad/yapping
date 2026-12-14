// Offline stand-in for the AI services, so every feature can be tried and
// tested without API keys. NOT a model: transcripts and LLM replies are the
// scripted ones below. Embeddings are real bag-of-words vectors, so the
// Memory Engine's similarity linking is genuinely computed.
//
//   node tools/mock-ai/server.mjs [port]      (default 8090)
//   Server URL and LLM endpoint: http://127.0.0.1:8090/v1
//
// POST /script {"next": n} picks the next transcript (tests use it).
import { createServer } from "node:http";
import { pathToFileURL } from "node:url";

export const SCRIPT = [
  {
    heard: "um send the portfolio report to Sarah tomorrow at 3 pm and uh I have an idea a pet tracker app",
    clean: "Send the portfolio report to Sarah tomorrow at 3 pm, and I have an idea: a pet tracker app.",
    translated: "Kirim laporan portofolio ke Sarah besok jam 3 sore, dan saya punya ide: aplikasi pelacak hewan.",
    items: [
      { kind: "task", title: "Send the portfolio report", due: "tomorrow at 3 pm", person: "Sarah", priority: "high", tags: ["work"] },
      { kind: "idea", title: "Pet tracker app", tags: ["startup"] },
    ],
  },
  {
    heard: "ehm besok jam 7 malam demo aplikasi pet tracker bareng Budi",
    clean: "Besok jam 7 malam demo aplikasi pet tracker bareng Budi.",
    translated: "Tomorrow at 7 pm, demo the pet tracker app with Budi.",
    items: [{ kind: "event", title: "Demo pet tracker app", due: "besok jam 7 malam", person: "Budi", tags: [] }],
  },
  { heard: "Add task, buy coffee." },
  { heard: "Search for pet tracker." },
  { heard: "Summarize this." },
];
const SUMMARY =
  "## Summary\nA portfolio report is due and a pet tracker app is taking shape.\n" +
  "## Action items\n- [ ] Sarah — receive the report\n- [ ] Budi — join the demo";

function embed(text) {
  const vector = new Array(256).fill(0);
  for (const word of text.toLowerCase().match(/[\p{L}\d]+/gu) ?? []) {
    let hash = 7;
    for (const char of word) hash = (hash * 31 + char.codePointAt(0)) >>> 0;
    vector[hash % 256] += 1;
  }
  return vector;
}

function reply(system, user) {
  const entry = SCRIPT.find((s) => s.clean && [s.clean, s.heard].some((t) => user.includes(t.slice(-16).replace(/\.$/, ""))));
  if (system.includes("voice-capture")) return JSON.stringify({ items: entry?.items ?? [] });
  if (system.includes("translation engine")) return entry?.translated ?? user;
  if (system.includes("cleanup engine")) return entry?.clean ?? user;
  return SUMMARY;
}

export function createMockAi() {
  let next = 0;
  let failing = false;
  return createServer(async (req, res) => {
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const send = (status, body) => {
      res.writeHead(status, {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "*",
      });
      res.end(JSON.stringify(body));
    };
    if (req.method === "OPTIONS") return send(200, {});
    const json = () => JSON.parse(Buffer.concat(chunks).toString());
    if (req.url === "/script") {
      const body = json();
      next = body.next ?? next;
      failing = body.failing ?? false;
      return send(200, { next, failing });
    }
    if (failing) return send(401, { error: { message: "Invalid API key" } });
    if (req.url === "/v1/audio/transcriptions") {
      const { heard } = SCRIPT[next % SCRIPT.length];
      next += 1;
      return send(200, { text: heard });
    }
    if (req.url === "/v1/embeddings") {
      return send(200, { data: json().input.map((text, index) => ({ index, embedding: embed(text) })) });
    }
    if (req.url === "/v1/chat/completions") {
      const [system, user] = json().messages.map((message) => message.content);
      return send(200, { choices: [{ message: { content: reply(system, user) } }] });
    }
    return send(404, { error: { message: "Not found" } });
  });
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const port = Number(process.argv[2] ?? 8090);
  createMockAi().listen(port, "127.0.0.1", () => console.log(`Mock AI on http://127.0.0.1:${port}/v1`));
}
