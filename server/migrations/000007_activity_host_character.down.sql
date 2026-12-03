DROP INDEX IF EXISTS idx_activities_host_character;
ALTER TABLE activities DROP COLUMN IF EXISTS host_character_id;
