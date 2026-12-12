-- Activity category: add raid (团队副本)

ALTER TYPE activity_category ADD VALUE IF NOT EXISTS 'raid';

COMMENT ON COLUMN activities.category IS 'dungeon|raid|quest|battleground|custom';
