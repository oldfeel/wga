-- Selected Forever dungeons on activities (LFG-style multi-select)

ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS instances JSONB NOT NULL DEFAULT '[]'::jsonb;

COMMENT ON COLUMN activities.instances IS 'Forever dungeon ids when category=dungeon; empty otherwise';
