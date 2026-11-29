-- RaidHelper-style role slots on activities + signup role

ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS slots JSONB NOT NULL DEFAULT '{"tank":2,"healer":4,"dps":14}'::jsonb;

ALTER TABLE activity_signups
    ADD COLUMN IF NOT EXISTS role TEXT;

COMMENT ON COLUMN activities.slots IS 'Role caps: {tank, healer, dps}';
COMMENT ON COLUMN activity_signups.role IS 'tank|healer|dps when status is signed/checked_in; null for backup/declined';
