-- Activity host character (which toon is opening the group)

ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS host_character_id UUID REFERENCES characters (id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_activities_host_character
    ON activities (host_character_id)
    WHERE host_character_id IS NOT NULL;

COMMENT ON COLUMN activities.host_character_id IS 'Character used to open/lead the group';
