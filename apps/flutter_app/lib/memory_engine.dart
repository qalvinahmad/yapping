import 'package:yapping_core/yapping_core.dart';

import 'memory_store.dart';
import 'settings_store.dart';

/// Embeddings client resolution: local Ollama (via the same `llmBaseUrl` used
/// for capture) takes priority since it's free and private; OpenAI is the
/// cloud fallback. No configured endpoint/key means Memory stays capture-only
/// (items are saved without vectors, so no auto-linking happens).
EmbeddingsClient? makeEmbeddingsClient(AppSettings settings) {
  if (settings.llmBaseUrl.isNotEmpty) {
    return EmbeddingsClient(
      EmbeddingsConfig(baseUrl: settings.llmBaseUrl, model: 'nomic-embed-text'),
    );
  }
  if (settings.openaiApiKey.isNotEmpty) {
    return EmbeddingsClient(EmbeddingsConfig.openAI(apiKey: settings.openaiApiKey));
  }
  return null;
}

/// Turn freshly captured intents into persisted inbox items. When the Memory
/// Engine is enabled and an embeddings client is available, each item is
/// embedded and linked to related earlier items (best-effort — a failed
/// embedding call never blocks saving the item itself).
Future<List<InboxItem>> addCapturedItems(
  MemoryStore store,
  List<CapturedItem> captured,
  AppSettings settings,
) async {
  final now = DateTime.now();
  final embeddings = settings.memoryEnabled ? makeEmbeddingsClient(settings) : null;

  final saved = <InboxItem>[];
  for (final item in captured) {
    var entry = InboxItem(
      id: '${now.microsecondsSinceEpoch}-${item.hashCode}',
      item: item,
      done: false,
      createdAt: now,
    );

    if (embeddings != null) {
      try {
        final vectors = await embeddings.embed([embeddingText(item)]);
        if (vectors.isNotEmpty) {
          entry = entry.copyWith(vector: vectors.first);
          final candidates = store.vectorCandidates(excludeId: entry.id);
          final related = findRelated(vectors.first, candidates);
          store.saveLinks(entry.id, related);
        }
      } catch (_) {
        // Memory is best-effort; the captured item is still saved without a vector.
      }
    }

    store.upsert(entry);
    saved.add(entry);
  }
  return saved;
}
