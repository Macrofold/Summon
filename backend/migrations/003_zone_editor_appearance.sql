-- Additive idempotent migration adding first-class Spatial Zone inspector fields
-- (description, default frosted blur surface style, optional custom Light/Dark appearance colors,
-- and forward-compatible extra_fields) to an existing Neon PostgreSQL database.

ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS zone_description TEXT NOT NULL DEFAULT '';
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS surface_style TEXT NOT NULL DEFAULT 'frosted_blur';
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS background_color_hex TEXT;
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS foreground_color_hex TEXT;
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS dark_background_color_hex TEXT;
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS dark_foreground_color_hex TEXT;
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS color_preset_id TEXT;
ALTER TABLE zones
    ADD COLUMN IF NOT EXISTS extra_fields JSONB NOT NULL DEFAULT '{}';
