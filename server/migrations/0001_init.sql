-- One row per calendar day. type NULL is a tombstone (workout removed), kept so
-- the deletion syncs to other devices. updated_at is epoch milliseconds and is
-- used for last-write-wins.
CREATE TABLE IF NOT EXISTS workouts (
  day        TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  type       TEXT NULL CHECK (type IN ('leg', 'push', 'pull')),
  updated_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS workouts_updated_at ON workouts (updated_at);
