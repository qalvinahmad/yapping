import type { CapturedItem } from "@yapping/core";

/**
 * Memory store (v0.5): IndexedDB replaces the v0.3 localStorage inbox.
 * Two object stores per spec/memory-action-contract.md:
 *   memory_items  { id, ...CapturedItem, done, createdAt, vector? }
 *   memory_links  { id (auto), itemA, itemB, score }
 */

export interface InboxItem extends CapturedItem {
  id: string;
  done: boolean;
  createdAt: string; // ISO 8601
  /** Embedding vector, present once the Memory Engine has processed the item. */
  vector?: number[];
}

export interface RelatedDisplay {
  id: string;
  title: string;
  score: number;
}

const DB_NAME = "yapping";
const DB_VERSION = 1;
const ITEMS_STORE = "memory_items";
const LINKS_STORE = "memory_links";
const LEGACY_INBOX_KEY = "yapping.inbox.v1";
const MAX_ITEMS = 500;

let dbPromise: Promise<IDBDatabase> | null = null;

function openDb(): Promise<IDBDatabase> {
  if (!dbPromise) {
    dbPromise = new Promise((resolve, reject) => {
      const request = indexedDB.open(DB_NAME, DB_VERSION);
      request.onupgradeneeded = () => {
        const db = request.result;
        if (!db.objectStoreNames.contains(ITEMS_STORE)) {
          db.createObjectStore(ITEMS_STORE, { keyPath: "id" });
        }
        if (!db.objectStoreNames.contains(LINKS_STORE)) {
          const links = db.createObjectStore(LINKS_STORE, {
            keyPath: "id",
            autoIncrement: true,
          });
          links.createIndex("itemA", "itemA");
          links.createIndex("itemB", "itemB");
        }
      };
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
  }
  return dbPromise;
}

function promisify<T>(request: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function runInStore(
  name: string,
  mode: IDBTransactionMode,
  fn: (store: IDBObjectStore) => void,
): Promise<void> {
  const db = await openDb();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(name, mode);
    fn(tx.objectStore(name));
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error);
  });
}

let migrated = false;

/** One-time migration of the v0.3 flat localStorage inbox into IndexedDB. */
async function migrateLegacyInbox(): Promise<void> {
  if (migrated) return;
  migrated = true;
  const raw = localStorage.getItem(LEGACY_INBOX_KEY);
  if (!raw) return;
  try {
    const legacy = JSON.parse(raw) as InboxItem[];
    if (legacy.length > 0) {
      await runInStore(ITEMS_STORE, "readwrite", (store) => {
        for (const item of legacy) store.put(item);
      });
    }
    localStorage.removeItem(LEGACY_INBOX_KEY);
  } catch {
    // Corrupt legacy data — nothing to migrate, leave the key for inspection.
  }
}

export async function loadInboxItems(): Promise<InboxItem[]> {
  await migrateLegacyInbox();
  const db = await openDb();
  const items = await promisify(
    db.transaction(ITEMS_STORE, "readonly").objectStore(ITEMS_STORE).getAll() as IDBRequest<
      InboxItem[]
    >,
  );
  return items
    .slice(0, MAX_ITEMS)
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
}

export async function saveInboxItem(item: InboxItem): Promise<void> {
  await runInStore(ITEMS_STORE, "readwrite", (store) => {
    store.put(item);
  });
}

export async function deleteInboxItem(id: string): Promise<void> {
  await runInStore(ITEMS_STORE, "readwrite", (store) => {
    store.delete(id);
  });
  await runInStore(LINKS_STORE, "readwrite", (store) => {
    // Best-effort cleanup; orphaned links are harmless but tidy this up anyway.
    const index = store.index("itemA");
    index.openCursor(id).onsuccess = (event) => {
      const cursor = (event.target as IDBRequest<IDBCursorWithValue | null>).result;
      cursor?.delete();
      cursor?.continue();
    };
  });
}

export async function clearInbox(): Promise<void> {
  const db = await openDb();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction([ITEMS_STORE, LINKS_STORE], "readwrite");
    tx.objectStore(ITEMS_STORE).clear();
    tx.objectStore(LINKS_STORE).clear();
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
}

export async function loadVectorCandidates(
  excludeId?: string,
): Promise<{ id: string; vector: number[] }[]> {
  const items = await loadInboxItems();
  return items
    .filter((item): item is InboxItem & { vector: number[] } => Boolean(item.vector))
    .filter((item) => item.id !== excludeId)
    .map((item) => ({ id: item.id, vector: item.vector }));
}

export async function saveLinks(
  itemId: string,
  related: { id: string; score: number }[],
): Promise<void> {
  if (related.length === 0) return;
  await runInStore(LINKS_STORE, "readwrite", (store) => {
    for (const r of related) {
      store.add({ itemA: itemId, itemB: r.id, score: r.score });
    }
  });
}

/** Related items for display, resolved to titles via the current item list. */
export async function relatedTitles(id: string): Promise<RelatedDisplay[]> {
  const db = await openDb();
  const [linksA, linksB, items] = await Promise.all([
    promisify(
      db
        .transaction(LINKS_STORE, "readonly")
        .objectStore(LINKS_STORE)
        .index("itemA")
        .getAll(id) as IDBRequest<{ itemA: string; itemB: string; score: number }[]>,
    ),
    promisify(
      db
        .transaction(LINKS_STORE, "readonly")
        .objectStore(LINKS_STORE)
        .index("itemB")
        .getAll(id) as IDBRequest<{ itemA: string; itemB: string; score: number }[]>,
    ),
    loadInboxItems(),
  ]);

  const byId = new Map(items.map((item) => [item.id, item.title]));
  const partners = [
    ...linksA.map((l) => ({ id: l.itemB, score: l.score })),
    ...linksB.map((l) => ({ id: l.itemA, score: l.score })),
  ];

  return partners
    .map((p) => ({ id: p.id, score: p.score, title: byId.get(p.id) ?? "" }))
    .filter((p) => p.title.length > 0)
    .sort((a, b) => b.score - a.score);
}
