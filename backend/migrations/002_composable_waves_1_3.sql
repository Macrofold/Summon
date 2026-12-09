-- Additive idempotent migration bringing an existing Neon PostgreSQL database provisioned from
-- pre-Waves-1-3 `001_initial_schema.sql` up to parity with Waves 1-3 Composable Workbench,
-- Spatial Zones, File Board Managed Vault assets, and Apple StoreKit one-time Pro receipts.

ALTER TABLE entitlements
    ADD COLUMN IF NOT EXISTS apple_pro_original_transaction_id TEXT UNIQUE;

ALTER TABLE workspaces
    ADD COLUMN IF NOT EXISTS app_bindings JSONB NOT NULL DEFAULT '[]';
ALTER TABLE workspaces
    ADD COLUMN IF NOT EXISTS theme_settings JSONB;
ALTER TABLE workspaces
    ADD COLUMN IF NOT EXISTS extra_fields JSONB NOT NULL DEFAULT '{}';

CREATE TABLE IF NOT EXISTS zones (
    id                        UUID PRIMARY KEY,
    workspace_id              UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title                     TEXT NOT NULL,
    tint                      TEXT NOT NULL DEFAULT 'neutral',
    expanded_frame            JSONB NOT NULL,
    collapsed_frame           JSONB NOT NULL,
    is_minimized              BOOLEAN NOT NULL DEFAULT FALSE,
    minimized_card_ids        JSONB NOT NULL DEFAULT '[]',
    z_index                   INT NOT NULL DEFAULT 0,
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_zones_owner ON zones(owner_user_id);
CREATE INDEX IF NOT EXISTS idx_zones_workspace ON zones(workspace_id);
CREATE INDEX IF NOT EXISTS idx_zones_deleted_at ON zones(deleted_at) WHERE deleted_at IS NOT NULL;

ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS dark_background_color_hex TEXT;
ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS dark_foreground_color_hex TEXT;
ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS presets JSONB NOT NULL DEFAULT '[]';
ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS type_payload JSONB NOT NULL DEFAULT '{}';
ALTER TABLE cards
    ADD COLUMN IF NOT EXISTS extra_fields JSONB NOT NULL DEFAULT '{}';

CREATE INDEX IF NOT EXISTS idx_cards_owner_file_board
    ON cards(owner_user_id) WHERE card_type = 'file_board';

ALTER TABLE assets
    ADD COLUMN IF NOT EXISTS mime_type TEXT NOT NULL DEFAULT 'image/png';
ALTER TABLE assets
    ADD COLUMN IF NOT EXISTS file_ext TEXT NOT NULL DEFAULT 'png';
