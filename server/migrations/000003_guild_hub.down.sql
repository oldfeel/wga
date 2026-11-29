DROP INDEX IF EXISTS idx_character_favorites_user;
DROP TABLE IF EXISTS character_favorites;
DROP TABLE IF EXISTS character_settings;
DROP TYPE IF EXISTS character_visibility;

ALTER TABLE guilds
    DROP COLUMN IF EXISTS verification_requested_at,
    DROP COLUMN IF EXISTS verification_request_message;
