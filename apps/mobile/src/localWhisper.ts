/**
 * On-device Whisper via whisper.rn (whisper.cpp bindings).
 *
 * Requires an Expo dev build (`npx expo run:ios` / `run:android`) — the
 * native module is not present in Expo Go, so everything here is loaded
 * lazily and fails with a clear message instead of crashing at startup.
 *
 * v0.3 limitation: whisper.rn consumes WAV files and expo-audio can only
 * record WAV on iOS (LINEARPCM). Android keeps using cloud providers here;
 * the Flutter app covers on-device Android via whisper_ggml.
 */
import { Directory, File, Paths } from "expo-file-system";
import { Platform } from "react-native";

const MODEL_FILE = "ggml-base.bin";
const MODEL_URL = `https://huggingface.co/ggerganov/whisper.cpp/resolve/main/${MODEL_FILE}`;

type WhisperModule = typeof import("whisper.rn");
type WhisperContext = Awaited<ReturnType<WhisperModule["initWhisper"]>>;

function loadModule(): WhisperModule | null {
  try {
    // eslint-disable-next-line @typescript-eslint/no-var-requires
    return require("whisper.rn") as WhisperModule;
  } catch {
    return null; // Expo Go or module not linked
  }
}

export function localWhisperUnavailableReason(): string | null {
  if (Platform.OS === "android") {
    return "Local mode is iOS-only for now (Android cannot record WAV yet — use the Flutter app or a cloud provider)";
  }
  if (loadModule() === null) {
    return "Local mode needs a dev build (npx expo run:ios), not Expo Go";
  }
  return null;
}

let contextPromise: Promise<WhisperContext> | null = null;

async function ensureContext(onStatus?: (status: string) => void): Promise<WhisperContext> {
  const whisper = loadModule();
  if (!whisper) throw new Error(localWhisperUnavailableReason() ?? "whisper.rn unavailable");

  if (!contextPromise) {
    contextPromise = (async () => {
      const models = new Directory(Paths.document, "models");
      if (!models.exists) models.create();
      const model = new File(models, MODEL_FILE);
      if (!model.exists) {
        onStatus?.("Downloading Whisper model (~142 MB, first time only)…");
        await File.downloadFileAsync(MODEL_URL, model);
      }
      onStatus?.("Loading model…");
      return whisper.initWhisper({ filePath: model.uri });
    })().catch((error) => {
      contextPromise = null; // allow retry after a failed download/init
      throw error;
    });
  }
  return contextPromise;
}

export async function transcribeLocally(
  wavUri: string,
  language: string,
  onStatus?: (status: string) => void,
): Promise<string> {
  const reason = localWhisperUnavailableReason();
  if (reason) throw new Error(reason);

  const context = await ensureContext(onStatus);
  onStatus?.("Transcribing on-device…");
  const { promise } = context.transcribe(wavUri, {
    language: language === "auto" ? undefined : language,
  });
  const { result } = await promise;
  const text = result.trim();
  if (!text) throw new Error("On-device whisper returned no text");
  return text;
}
