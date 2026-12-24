-- Body weight, at most one entry per day. kg NULL is a tombstone (entry
-- removed), kept so the deletion syncs. updated_at is epoch ms for
-- last-write-wins, same as workouts.
CREATE TABLE IF NOT EXISTS weights (
  day        TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  kg         REAL NULL CHECK (kg BETWEEN 20 AND 400),
  updated_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS weights_updated_at ON weights (updated_at);
