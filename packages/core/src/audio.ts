import { TranscriptionError, type AudioSource } from "./types.js";

/** Decode base64 to bytes without Node's Buffer so it runs on web and RN. */
export function base64ToBytes(base64: string): Uint8Array {
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function bytesToBase64(bytes: Uint8Array): string {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

export async function blobToBase64(blob: Blob): Promise<string> {
  const buffer = await blob.arrayBuffer();
  return bytesToBase64(new Uint8Array(buffer));
}

/** Resolve any AudioSource to a Blob. `fileUri` is fetched (works in RN and browsers). */
export async function audioToBlob(audio: AudioSource): Promise<Blob> {
  switch (audio.kind) {
    case "blob":
      return audio.blob;
    case "base64": {
      const bytes = base64ToBytes(audio.base64);
      return new Blob([bytes.buffer as ArrayBuffer], { type: audio.mimeType });
    }
    case "fileUri": {
      const response = await fetch(audio.uri);
      if (!response.ok) {
        throw new TranscriptionError(
          "invalid_response",
          `Could not read audio file at ${audio.uri}`,
        );
      }
      return response.blob();
    }
  }
}

/** Resolve any AudioSource to base64 (needed by OpenRouter input_audio). */
export async function audioToBase64(audio: AudioSource): Promise<string> {
  if (audio.kind === "base64") return audio.base64;
  return blobToBase64(await audioToBlob(audio));
}

/**
 * Append audio as a multipart file field. In React Native, Blob support in
 * FormData is unreliable, so `fileUri` sources use RN's `{uri, name, type}`
 * file-object convention instead.
 */
export async function appendAudioFile(
  form: FormData,
  field: string,
  audio: AudioSource,
): Promise<void> {
  if (audio.kind === "fileUri") {
    form.append(field, {
      uri: audio.uri,
      name: audio.fileName,
      type: audio.mimeType,
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
    } as any);
    return;
  }
  const blob = await audioToBlob(audio);
  form.append(field, blob, audio.fileName);
}

/** OpenRouter input_audio accepts only wav or mp3. */
export function openRouterAudioFormat(mimeType: string): "wav" | "mp3" {
  const normalized = mimeType.toLowerCase();
  if (normalized.includes("mp3") || normalized.includes("mpeg")) return "mp3";
  return "wav";
}
