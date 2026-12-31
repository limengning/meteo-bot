import type SyncDatabase from '../../sqlite/sync-database'

const BOT_PR_WATCH_TABLE_SQL = `
  CREATE TABLE IF NOT EXISTS bot_pr_watches (
    bot_id TEXT NOT NULL,
    pr_subject TEXT NOT NULL,
    item_uid TEXT NOT NULL,
    paused_reason TEXT,
    updated_at INTEGER NOT NULL,
    data TEXT NOT NULL,
    PRIMARY KEY (bot_id, pr_subject)
  );
  CREATE INDEX IF NOT EXISTS idx_bot_pr_watches_pr ON bot_pr_watches(pr_subject);
  CREATE INDEX IF NOT EXISTS idx_bot_pr_watches_item ON bot_pr_watches(item_uid);
  CREATE INDEX IF NOT EXISTS idx_bot_pr_watches_open
    ON bot_pr_watches(bot_id) WHERE paused_reason IS NULL OR paused_reason NOT IN ('merged', 'closed');
  CREATE INDEX IF NOT EXISTS idx_bot_pr_watches_active_updated
    ON bot_pr_watches(updated_at DESC) WHERE paused_reason IS NULL;
  CREATE INDEX IF NOT EXISTS idx_bot_pr_watches_active_bot
    ON bot_pr_watches(bot_id, updated_at DESC) WHERE paused_reason IS NULL;
`

export function ensureBotPrWatchesTable(db: SyncDatabase): void {
  const exists = db
    .prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'bot_pr_watches'")
    .get()
  if (!exists) {
    db.exec(BOT_PR_WATCH_TABLE_SQL)
  }
}
