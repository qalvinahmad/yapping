# Findings: continuous, real-time voice-to-text

Reviewed by reading the code on `main`; nothing here was measured on a device.

The use case: recording a long session (a meeting or a lecture) where the text appears while people talk and the AI steps run afterwards.

## Findings

| # | Problem | Where | Effect |
|---|---|---|---|
| 1 | Audio is transcribed only after recording stops. There are no interim results. | `apps/web/src/App.tsx` (`recorder.onstop`), `apps/flutter_app/lib/home_page.dart` (`_stopAndTranscribe`), `apps/mobile/App.tsx` | The user cannot see whether anything is being heard. |
| 2 | A failed transcription loses the audio. Flutter deletes the file in `finally`; web drops the blob. | same files | One network or provider error loses the whole dictation. |
| 3 | Web keeps recorded chunks in memory only. | `chunksRef` in `App.tsx` | A reload or crash loses the recording. |
| 4 | Long audio is sent in one request. Only the Swift code splits it (`AudioSplitter.swift`, used for Apple Speech). | TypeScript and Dart cores | 16 kHz mono WAV is about 1.9 MB per minute, so a 25 MB upload limit (check each provider) is reached after about 13 minutes. |

## Suggested solution

1. **Keep the audio until text is saved** (small, fixes 2): delete the file or blob only on success and offer "Retry" on failure.
2. **Chunked capture** (fixes 1, 3 and 4): cut the recording at the quietest moment every 10 to 30 seconds, as `AudioSplitter` does, transcribe each chunk through the existing `transcribeWithFallback`, and append the text. Persist each chunk (IndexedDB on web, temp files elsewhere) until its text is saved.
3. **Optional live preview**: browser `SpeechRecognition` or the platform recogniser for interim words, replaced by the chunk result. Label it as a preview, because these engines may send audio to their vendor.
4. **Run clean-up and capture once, on the full transcript**, after recording stops.
5. Write the chunking and joining rules in `spec/streaming-contract.md` with shared fixtures, so the three cores stay in step.

## Suggested order

Step 1 first (hours), then step 2 on web, then the Dart core and Flutter, then mobile. Step 3 last.
