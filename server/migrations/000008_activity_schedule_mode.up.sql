-- Activity schedule: fill when roster is full vs fixed start time

DO $$ BEGIN
    CREATE TYPE activity_schedule_mode AS ENUM ('fill', 'scheduled');
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

ALTER TABLE activities
    ADD COLUMN IF NOT EXISTS schedule_mode activity_schedule_mode NOT NULL DEFAULT 'scheduled';

COMMENT ON COLUMN activities.schedule_mode IS 'fill=在线组满开 | scheduled=预约时间';
