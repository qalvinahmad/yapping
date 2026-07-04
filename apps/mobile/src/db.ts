import AsyncStorage from "@react-native-async-storage/async-storage";
import type { CapturedItem } from "@yapping/core";
import * as SQLite from "expo-sqlite";

/**
 * Memory store (v0.5): expo-sqlite replaces the v0.3 AsyncStorage inbox.
 * Two tables per spec/memory-action-contract.md: memory_items, memory_links.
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

const LEGACY_INBOX_KEY = "yapping.inbox.v1";
const MAX_ITEMS = 500;

let dbPromise: Promise<SQLite.SQLiteDatabase> | null = null;

async function openDb(): Promise<SQLite.SQLiteDatabase> {
  if (!dbPromise) {
    dbPromise = (async () => {
      const db = await SQLite.openDatabaseAsync("yapping.db");
      await db.execAsync(`
        CREATE TABLE IF NOT EXISTS memory_items (
          id TEXT PRIMARY KEY,
          kind TEXT NOT NULL,
          title TEXT NOT NULL,
          details TEXT,
          due TEXT,
          person TEXT,
          project TEXT,
          tags TEXT NOT NULL,
          priority TEXT,
          mood TEXT,
          done INTEGER NOT NULL,
          createdAt TEXT NOT NULL,
          vector TEXT
        );
        CREATE TABLE IF NOT EXISTS memory_links (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          itemA TEXT NOT NULL,
          itemB TEXT NOT NULL,
          score REAL NOT NULL
        );
      `);
      await migrateLegacyInbox(db);
      return db;
    })();
  }
  return dbPromise;
}

interface Row {
  id: string;
  kind: string;
  title: string;
  details: string | null;
  due: string | null;
  person: string | null;
  project: string | null;
  tags: string;
  priority: string | null;
  mood: string | null;
  done: number;
  createdAt: string;
  vector: string | null;
}

function rowToItem(row: Row): InboxItem {
  return {
    id: row.id,
    kind: row.kind as InboxItem["kind"],
    title: row.title,
    details: row.details ?? undefined,
    due: row.due ?? undefined,
    person: row.person ?? undefined,
    project: row.project ?? undefined,
    tags: JSON.parse(row.tags) as string[],
    priority: (row.priority ?? undefined) as InboxItem["priority"],
    mood: row.mood ?? undefined,
    done: row.done === 1,
    createdAt: row.createdAt,
    vector: row.vector ? (JSON.parse(row.vector) as number[]) : undefined,
  };
}

let migrated = false;

/** One-time migration of the v0.3 flat AsyncStorage inbox into SQLite. */
async function migrateLegacyInbox(db: SQLite.SQLiteDatabase): Promise<void> {
  if (migrated) return;
  migrated = true;
  const raw = await AsyncStorage.getItem(LEGACY_INBOX_KEY);
  if (!raw) return;
  try {
    const legacy = JSON.parse(raw) as InboxItem[];
    for (const item of legacy) {
      await upsertInto(db, item);
    }
  } catch {
    // Corrupt legacy data — nothing to migrate.
  }
  await AsyncStorage.removeItem(LEGACY_INBOX_KEY);
}

async function upsertInto(db: SQLite.SQLiteDatabase, item: InboxItem): Promise<void> {
  await db.runAsync(
    `INSERT OR REPLACE INTO memory_items
      (id, kind, title, details, due, person, project, tags, priority, mood, done, createdAt, vector)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      item.id,
      item.kind,
      item.title,
      item.details ?? null,
      item.due ?? null,
      item.person ?? null,
      item.project ?? null,
      JSON.stringify(item.tags),
      item.priority ?? null,
      item.mood ?? null,
      item.done ? 1 : 0,
      item.createdAt,
      item.vector ? JSON.stringify(item.vector) : null,
    ],
  );
}

export async function loadInboxItems(): Promise<InboxItem[]> {
  const db = await openDb();
  const rows = await db.getAllAsync<Row>(
    "SELECT * FROM memory_items ORDER BY createdAt DESC LIMIT ?",
    [MAX_ITEMS],
  );
  return rows.map(rowToItem);
}

export async function saveInboxItem(item: InboxItem): Promise<void> {
  const db = await openDb();
  await upsertInto(db, item);
}

export async function deleteInboxItem(id: string): Promise<void> {
  const db = await openDb();
  await db.runAsync("DELETE FROM memory_items WHERE id = ?", [id]);
  await db.runAsync("DELETE FROM memory_links WHERE itemA = ? OR itemB = ?", [id, id]);
}

export async function clearInbox(): Promise<void> {
  const db = await openDb();
  await db.execAsync("DELETE FROM memory_items; DELETE FROM memory_links;");
}

export async function loadVectorCandidates(
  excludeId?: string,
): Promise<{ id: string; vector: number[] }[]> {
  const db = await openDb();
  const rows = await db.getAllAsync<{ id: string; vector: string }>(
    "SELECT id, vector FROM memory_items WHERE vector IS NOT NULL",
  );
  return rows
    .filter((row) => row.id !== excludeId)
    .map((row) => ({ id: row.id, vector: JSON.parse(row.vector) as number[] }));
}

export async function saveLinks(
  itemId: string,
  related: { id: string; score: number }[],
): Promise<void> {
  if (related.length === 0) return;
  const db = await openDb();
  for (const r of related) {
    await db.runAsync("INSERT INTO memory_links (itemA, itemB, score) VALUES (?, ?, ?)", [
      itemId,
      r.id,
      r.score,
    ]);
  }
}

/** Related items for display, resolved to titles via the current item list. */
export async function relatedTitles(id: string): Promise<RelatedDisplay[]> {
  const db = await openDb();
  const rows = await db.getAllAsync<{ itemA: string; itemB: string; score: number }>(
    "SELECT itemA, itemB, score FROM memory_links WHERE itemA = ? OR itemB = ?",
    [id, id],
  );
  if (rows.length === 0) return [];

  const items = await loadInboxItems();
  const byId = new Map(items.map((item) => [item.id, item.title]));

  return rows
    .map((row) => {
      const partnerId = row.itemA === id ? row.itemB : row.itemA;
      return { id: partnerId, score: row.score, title: byId.get(partnerId) ?? "" };
    })
    .filter((r) => r.title.length > 0)
    .sort((a, b) => b.score - a.score);
}
