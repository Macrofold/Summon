CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- Summon's own stable user identity (Auth0 stays cleanly swappable!)
-- users.email holds the primary contact email; auth_identities.email holds each linked provider's email (e.g. Apple Hide My Email + Google).
CREATE TABLE users (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email                TEXT NOT NULL,
    email_normalized     TEXT NOT NULL UNIQUE,
    email_verified       BOOLEAN NOT NULL DEFAULT FALSE,
    display_name         TEXT NOT NULL DEFAULT '',
    storage_bytes_used   BIGINT NOT NULL DEFAULT 0,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- External identity provider links (multiple Auth0 providers -> one users.id)
CREATE TABLE auth_identities (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                 UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    provider                TEXT NOT NULL,          -- 'auth0' | 'google-oauth2' | 'apple'
    provider_sub            TEXT NOT NULL,          -- Full Auth0 user_id e.g. 'google-oauth2|123...'
    email                   TEXT,
    apple_refresh_token_enc TEXT,                   -- AES-256-GCM encrypted Apple/Google refresh token for Guideline 5.1.1(v) revocation
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (provider, provider_sub)
);
CREATE INDEX idx_auth_identities_user ON auth_identities(user_id);

-- Unified StoreKit 2 + Stripe orthogonal entitlement (one authoritative row per user)
CREATE TABLE entitlements (
    user_id                           UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    pro_unlocked_permanently          BOOLEAN NOT NULL DEFAULT FALSE,   -- True forever after $29 Summon Pro purchase
    stripe_pro_payment_intent_id      TEXT UNIQUE,                      -- PaymentIntent ID (`pi_...`) for fresh receipt lookup & refund checks
    source                            TEXT NOT NULL DEFAULT 'none',     -- 'none' | 'apple_iap' | 'stripe'
    status                            TEXT NOT NULL DEFAULT 'inactive', -- Cloud Sync status: 'active' | 'grace_period' | 'lapsed' | 'inactive'
    billing_interval                  TEXT,                             -- 'monthly' | 'annual' | NULL
    cancel_at_period_end              BOOLEAN NOT NULL DEFAULT FALSE,
    stripe_customer_id                TEXT UNIQUE,
    stripe_subscription_id            TEXT UNIQUE,
    apple_original_transaction_id     TEXT UNIQUE,
    apple_pro_original_transaction_id TEXT UNIQUE,
    current_period_end                TIMESTAMPTZ,
    cloud_archive_until               TIMESTAMPTZ,                      -- >= current_period_end + 90 days on Cloud Sync lapse
    updated_at                        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_entitlements_lapsed_archive ON entitlements(cloud_archive_until)
    WHERE status = 'lapsed' AND cloud_archive_until IS NOT NULL;

-- Durable Stripe webhook event deduplication (pruned after 90 days by nightlyCleanup)
CREATE TABLE processed_stripe_events (
    event_id      TEXT PRIMARY KEY,
    event_type    TEXT NOT NULL,
    processed_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_processed_stripe_events_processed_at ON processed_stripe_events(processed_at);

CREATE TABLE devices (
    id                   UUID PRIMARY KEY,                          -- Client-generated stable device UUID
    user_id              UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_name          TEXT NOT NULL,
    platform             TEXT NOT NULL,                             -- 'macos' | 'windows'
    edition              TEXT NOT NULL,                             -- 'Summon' | 'Summon Direct' | 'Summon Windows'
    os_version           TEXT NOT NULL,
    app_version          TEXT NOT NULL,
    last_synced_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at           TIMESTAMPTZ,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_devices_user ON devices(user_id) WHERE revoked_at IS NULL;

-- Workspaces (owner_user_id ready for v2.0 Multiplayer workspace_members)
CREATE TABLE workspaces (
    id                        UUID PRIMARY KEY,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name                      TEXT NOT NULL,
    creation_order            INT NOT NULL,
    master_list_frame         JSONB NOT NULL,
    master_list_scroll_offset DOUBLE PRECISION NOT NULL DEFAULT 0,
    app_bindings              JSONB NOT NULL DEFAULT '[]',
    theme_settings            JSONB,
    extra_fields              JSONB NOT NULL DEFAULT '{}',
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,                          -- Non-null = in 30-day Trash
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_workspaces_owner ON workspaces(owner_user_id);
CREATE INDEX idx_workspaces_owner_deleted ON workspaces(owner_user_id, deleted_at) WHERE deleted_at IS NOT NULL;
CREATE INDEX idx_workspaces_deleted_at ON workspaces(deleted_at) WHERE deleted_at IS NOT NULL;

CREATE TABLE zones (
    id                        UUID PRIMARY KEY,
    workspace_id              UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title                     TEXT NOT NULL,
    zone_description          TEXT NOT NULL DEFAULT '',
    tint                      TEXT NOT NULL DEFAULT 'neutral',
    surface_style             TEXT NOT NULL DEFAULT 'frosted_blur',
    background_color_hex      TEXT,
    foreground_color_hex      TEXT,
    dark_background_color_hex TEXT,
    dark_foreground_color_hex TEXT,
    color_preset_id           TEXT,
    expanded_frame            JSONB NOT NULL,
    collapsed_frame           JSONB NOT NULL,
    is_minimized              BOOLEAN NOT NULL DEFAULT FALSE,
    minimized_card_ids        JSONB NOT NULL DEFAULT '[]',
    z_index                   INT NOT NULL DEFAULT 0,
    extra_fields              JSONB NOT NULL DEFAULT '{}',
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_zones_owner ON zones(owner_user_id);
CREATE INDEX idx_zones_workspace ON zones(workspace_id);
CREATE INDEX idx_zones_deleted_at ON zones(deleted_at) WHERE deleted_at IS NOT NULL;

CREATE TABLE cards (
    id                        UUID PRIMARY KEY,
    workspace_id              UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    owner_user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    card_type                 TEXT NOT NULL,
    title                     TEXT NOT NULL,
    card_description          TEXT NOT NULL DEFAULT '',
    segments                  JSONB NOT NULL DEFAULT '[]',
    label_mode                TEXT NOT NULL DEFAULT 'text',
    show_title_on_card        BOOLEAN NOT NULL DEFAULT TRUE,
    symbol_name               TEXT,
    image_asset_id            CHAR(64),
    terminal_directory        TEXT NOT NULL DEFAULT '',
    terminal_command          TEXT NOT NULL DEFAULT '',
    terminal_shell            TEXT,
    show_mini_terminal        BOOLEAN NOT NULL DEFAULT FALSE,
    browser_url               TEXT NOT NULL DEFAULT 'https://google.com',
    browser_expanded_frame    JSONB,
    background_color_hex      TEXT NOT NULL,
    foreground_color_hex      TEXT NOT NULL,
    dark_background_color_hex TEXT,
    dark_foreground_color_hex TEXT,
    color_preset_id           TEXT,
    is_dedicated_visible      BOOLEAN NOT NULL DEFAULT TRUE,
    has_been_displayed        BOOLEAN NOT NULL DEFAULT TRUE,
    frame                     JSONB NOT NULL,
    z_index                   INT NOT NULL DEFAULT 0,
    presets                   JSONB NOT NULL DEFAULT '[]',
    type_payload              JSONB NOT NULL DEFAULT '{}',
    extra_fields              JSONB NOT NULL DEFAULT '{}',
    server_rev                BIGINT NOT NULL DEFAULT 1,
    field_timestamps          JSONB NOT NULL DEFAULT '{}',
    deleted_at                TIMESTAMPTZ,
    deleted_by_device_id      UUID,
    created_at                TIMESTAMPTZ NOT NULL,
    updated_at                TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_cards_owner ON cards(owner_user_id);
CREATE INDEX idx_cards_workspace ON cards(workspace_id);
CREATE INDEX idx_cards_owner_deleted ON cards(owner_user_id, deleted_at) WHERE deleted_at IS NOT NULL;
CREATE INDEX idx_cards_deleted_at ON cards(deleted_at) WHERE deleted_at IS NOT NULL;
CREATE INDEX idx_cards_owner_asset ON cards(owner_user_id, image_asset_id) WHERE image_asset_id IS NOT NULL;
CREATE INDEX idx_cards_owner_file_board ON cards(owner_user_id) WHERE card_type = 'file_board';

CREATE TABLE custom_themes (
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    id                   TEXT NOT NULL,
    name                 TEXT NOT NULL,
    payload              JSONB NOT NULL,
    server_rev           BIGINT NOT NULL DEFAULT 1,
    field_timestamps     JSONB NOT NULL DEFAULT '{}',
    deleted_at           TIMESTAMPTZ,
    created_at           TIMESTAMPTZ NOT NULL,
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_user_id, id)
);

CREATE TABLE user_preferences (
    user_id              UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    ergonomics           JSONB NOT NULL DEFAULT '{}',               -- editorFrame, recentCardTypes
    active_appearance    JSONB NOT NULL DEFAULT '{}',               -- opt-in synced appearance snapshot
    shortcuts_by_os      JSONB NOT NULL DEFAULT '{}',               -- { "macos": {...}, "windows": {...} }
    server_rev           BIGINT NOT NULL DEFAULT 1,
    field_timestamps     JSONB NOT NULL DEFAULT '{}',
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Monotonic per-user change log powering O(changed rows) cursor pulls (eliminates clock-skew bugs!)
CREATE TABLE sync_changes (
    seq                  BIGSERIAL PRIMARY KEY,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    entity_type          TEXT NOT NULL,                             -- 'workspace' | 'zone' | 'card' | 'custom_theme' | 'preferences' | 'revision' | 'trash'
    entity_id            TEXT NOT NULL,
    server_rev           BIGINT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_sync_changes_owner_seq ON sync_changes(owner_user_id, seq);

-- Idempotency table preventing duplicate mutations on network retries (pruned after 7 days)
CREATE TABLE applied_mutations (
    mutation_id          UUID PRIMARY KEY,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    response_json        JSONB NOT NULL,
    applied_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_applied_mutations_age ON applied_mutations(applied_at);

-- Card Version History (author + device attributed for seamless v2.0 Multiplayer reuse; JSONB TOAST-compressed in Postgres)
CREATE TABLE card_revisions (
    id                   UUID PRIMARY KEY,
    card_id              UUID NOT NULL,
    workspace_id         UUID NOT NULL,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_device_id      UUID,
    actor_device_name    TEXT NOT NULL,
    revision_kind        TEXT NOT NULL,                             -- 'auto' | 'named' | 'pre_restore' | 'conflict_backup' | 'pre_delete'
    label                TEXT,
    is_pinned            BOOLEAN NOT NULL DEFAULT FALSE,
    summary              TEXT NOT NULL,
    content_hash         CHAR(64) NOT NULL,
    snapshot             JSONB NOT NULL,
    byte_size            INT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_card_revisions_lookup ON card_revisions(owner_user_id, card_id, created_at DESC);
CREATE INDEX idx_card_revisions_owner_workspace ON card_revisions(owner_user_id, workspace_id);
CREATE INDEX idx_card_revisions_prune ON card_revisions(created_at) WHERE is_pinned = FALSE;

CREATE TABLE workspace_activity (
    id                   UUID PRIMARY KEY,
    workspace_id         UUID NOT NULL,
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    actor_device_name    TEXT NOT NULL,
    event_type           TEXT NOT NULL,
    target_card_id       UUID,
    target_title         TEXT NOT NULL,
    created_at           TIMESTAMPTZ NOT NULL
);
CREATE INDEX idx_workspace_activity_lookup ON workspace_activity(owner_user_id, workspace_id, created_at DESC);

CREATE TABLE assets (
    owner_user_id        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    sha256               CHAR(64) NOT NULL,
    byte_size            INT NOT NULL,
    mime_type            TEXT NOT NULL DEFAULT 'image/png',
    file_ext             TEXT NOT NULL DEFAULT 'png',
    s3_key               TEXT NOT NULL,                             -- users/<user_id>/assets/<sha256>.<ext>
    uploaded_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (owner_user_id, sha256)
);
CREATE INDEX idx_assets_uploaded_at ON assets(uploaded_at);
