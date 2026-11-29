-- Activity category: dungeon / quest / battleground / custom

DO $$ BEGIN
    CREATE TYPE activity_category AS ENUM ('dungeon', 'quest', 'battleground', 'custom');
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS category activity_category NOT NULL DEFAULT 'custom';

COMMENT ON COLUMN activities.category IS 'dungeon|quest|battleground|custom';
