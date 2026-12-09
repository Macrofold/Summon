-- Additive idempotent migration adding unified 3-state element appearance (`workspace` | `theme` | `custom`
-- with Light/Dark independent colors, frost/blur bar, frame styling, borders, shadow, and typography)
-- to both `cards` and `zones` in Neon PostgreSQL.

ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS appearance_json JSONB;

ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS appearance_json JSONB;
