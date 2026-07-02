/**
 * In-browser Whisper via transformers.js, loaded lazily from CDN so the
 * app bundle stays small and the dependency is only fetched when the user
 * picks the local provider. The model is cached by the browser afterwards.
 */

const CDN_URL =
  "https://cdn.jsdelivr.net/npm/@huggingface/transformers@3.3.3";
const MODEL_ID = "onnx-community/whisper-base";

type Transcriber = (
  audio: Float32Array,
  options: Record<string, unknown>,
) => Promise<{ text: string } | Array<{ text: string }>>;

let transcriberPromise: Promise<Transcriber> | null = null;

export type LocalProgress = (status: string) => void;

async function loadTranscriber(onProgress?: LocalProgress): Promise<Transcriber> {
  if (!transcriberPromise) {
    transcriberPromise = (async () => {
      onProgress?.("Loading transformers.js…");
      const { pipeline } = await import(/* @vite-ignore */ CDN_URL);
      onProgress?.("Downloading Whisper model (first time only)…");
      const transcriber = await pipeline("automatic-speech-recognition", MODEL_ID, {
        progress_callback: (p: { status?: string; progress?: number }) => {
          if (p.status === "progress" && typeof p.progress === "number") {
            onProgress?.(`Downloading model… ${p.progress.toFixed(0)}%`);
          }
        },
      });
      return transcriber as unknown as Transcriber;
    })().catch((error) => {
      transcriberPromise = null; // allow retry after a failed load
      throw error;
    });
  }
  return transcriberPromise;
}

/** Decode a recorded blob to 16 kHz mono PCM, as Whisper expects. */
async function blobToPcm(blob: Blob): Promise<Float32Array> {
  const arrayBuffer = await blob.arrayBuffer();
  const AudioContextCtor =
    window.AudioContext ??
    (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
  const context = new AudioContextCtor({ sampleRate: 16000 });
  try {
    const decoded = await context.decodeAudioData(arrayBuffer);
    return decoded.getChannelData(0).slice();
  } finally {
    await context.close();
  }
}

export async function transcribeLocally(
  blob: Blob,
  language: string,
  onProgress?: LocalProgress,
): Promise<string> {
  const transcriber = await loadTranscriber(onProgress);
  onProgress?.("Transcribing on-device…");
  const pcm = await blobToPcm(blob);
  const options: Record<string, unknown> = {
    chunk_length_s: 30,
    task: "transcribe",
  };
  if (language !== "auto") {
    options.language = language;
  }
  const output = await transcriber(pcm, options);
  const text = Array.isArray(output) ? output.map((o) => o.text).join(" ") : output.text;
  return text.trim();
}
