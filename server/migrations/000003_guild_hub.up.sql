-- Guild verification request + character privacy/favorites

ALTER TABLE guilds
    ADD COLUMN IF NOT EXISTS verification_requested_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS verification_request_message TEXT;

CREATE TYPE character_visibility AS ENUM ('guild', 'officers', 'private');

CREATE TABLE IF NOT EXISTS character_settings (
    user_id         UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    character_id    UUID NOT NULL REFERENCES characters (id) ON DELETE CASCADE,
    visibility      character_visibility NOT NULL DEFAULT 'guild',
    hidden          BOOLEAN NOT NULL DEFAULT false,
    upload_enabled  BOOLEAN NOT NULL DEFAULT true,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, character_id)
);

CREATE TABLE IF NOT EXISTS character_favorites (
    user_id         UUID NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    character_id    UUID NOT NULL REFERENCES characters (id) ON DELETE CASCADE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, character_id)
);

CREATE INDEX IF NOT EXISTS idx_character_favorites_user
    ON character_favorites (user_id, created_at DESC);
