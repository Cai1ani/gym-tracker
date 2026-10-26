-- Allow 'upper' and 'lower'. SQLite can't change a CHECK constraint in place,
-- so rebuild the table and copy every row (tombstones included).
CREATE TABLE workouts_new (
  day        TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  type       TEXT NULL CHECK (type IN ('push', 'pull', 'leg', 'upper', 'lower')),
  updated_at INTEGER NOT NULL
);

INSERT INTO workouts_new (day, type, updated_at)
SELECT day, type, updated_at FROM workouts;

DROP TABLE workouts;
ALTER TABLE workouts_new RENAME TO workouts;

CREATE INDEX IF NOT EXISTS workouts_updated_at ON workouts (updated_at);
