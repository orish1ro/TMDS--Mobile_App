-- ============================================================================
-- Enforce case-insensitive, trimmed uniqueness on public.profiles.email
-- ============================================================================
-- Safe, non-destructive, idempotent migration.
-- If any duplicate emails already exist in public.profiles, resolve them first
-- before running this migration.
-- ============================================================================

BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_email_lower_unique
    ON public.profiles (lower(trim(email)))
    WHERE email IS NOT NULL AND trim(email) <> '';

COMMIT;
