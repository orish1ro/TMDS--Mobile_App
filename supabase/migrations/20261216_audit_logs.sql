-- ============================================================================
-- TMDS Admin-Only Audit Logs Migration
-- ============================================================================
-- Safe, non-destructive, idempotent migration. Does NOT drop or reset data.
-- Run this in the Supabase SQL Editor AFTER supabase_schema.sql and
-- supabase_permissions.sql have been applied.
-- ============================================================================

BEGIN;

-- 1. Create audit_logs table
CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID,
    user_name TEXT,
    role TEXT,
    action TEXT NOT NULL,
    table_name TEXT NOT NULL,
    record_id TEXT NOT NULL,
    old_data JSONB,
    new_data JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at
    ON public.audit_logs (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_created
    ON public.audit_logs (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_action_created
    ON public.audit_logs (action, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_audit_logs_table_created
    ON public.audit_logs (table_name, created_at DESC);

-- 2. Strip sensitive fields (passwords/tokens/secrets) before storing JSONB
CREATE OR REPLACE FUNCTION public.sanitize_audit_jsonb(p_data JSONB)
RETURNS JSONB
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE
        WHEN p_data IS NULL THEN NULL
        ELSE p_data
            - 'password'
            - 'encrypted_password'
            - 'token'
            - 'access_token'
            - 'refresh_token'
            - 'recovery_token'
            - 'confirmation_token'
            - 'secret'
            - 'api_key'
            - 'service_role_key'
    END;
$$;

-- 3. Generic audit trigger function (uses JSONB access so it works safely on all tables)
CREATE OR REPLACE FUNCTION public.log_audit_event()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_old_raw JSONB;
    v_new_raw JSONB;
    v_ref_row JSONB;
    v_actor_id UUID;
    v_setting_actor TEXT;
    v_user_name TEXT;
    v_role TEXT;
    v_record_id TEXT;
    v_action TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_old_raw := NULL;
        v_new_raw := to_jsonb(NEW);
        v_ref_row := v_new_raw;
    ELSIF TG_OP = 'UPDATE' THEN
        v_old_raw := to_jsonb(OLD);
        v_new_raw := to_jsonb(NEW);
        IF v_old_raw IS NOT DISTINCT FROM v_new_raw THEN
            RETURN NEW;
        END IF;
        v_ref_row := v_new_raw;
    ELSIF TG_OP = 'DELETE' THEN
        v_old_raw := to_jsonb(OLD);
        v_new_raw := NULL;
        v_ref_row := v_old_raw;
    ELSE
        RETURN NULL;
    END IF;

    -- Wrap audit write so an unexpected audit error never blocks normal app writes
    BEGIN
        -- Resolve actor: authenticated JWT user first, then transaction-local Edge Function actor
        v_actor_id := auth.uid();
        IF v_actor_id IS NULL THEN
            v_setting_actor := NULLIF(current_setting('app.audit_actor_id', true), '');
            IF v_setting_actor IS NOT NULL THEN
                BEGIN
                    v_actor_id := v_setting_actor::uuid;
                EXCEPTION WHEN OTHERS THEN
                    v_actor_id := NULL;
                END;
            END IF;
        END IF;

        IF v_actor_id IS NOT NULL THEN
            SELECT p.display_name, p.role
              INTO v_user_name, v_role
              FROM public.profiles p
             WHERE p.id = v_actor_id
             LIMIT 1;

            v_user_name := COALESCE(NULLIF(trim(v_user_name), ''), 'Unknown User');
            v_role := COALESCE(NULLIF(trim(v_role), ''), 'unknown');
        ELSE
            v_user_name := 'System';
            v_role := 'system';
        END IF;

        -- Extract record_id safely for both single-PK and composite-PK tables
        IF TG_TABLE_NAME = 'module_permissions' THEN
            v_record_id := COALESCE(v_ref_row->>'user_id', '') || ':' || COALESCE(v_ref_row->>'module', '');
        ELSE
            v_record_id := COALESCE(v_ref_row->>'id', '');
        END IF;

        -- Classify action accurately per table
        IF TG_OP = 'INSERT' THEN
            v_action := 'create';
        ELSIF TG_OP = 'DELETE' THEN
            v_action := 'delete';
        ELSE
            v_action := 'update';

            IF TG_TABLE_NAME = 'bookings' THEN
                IF (v_old_raw->>'cancelled_at' IS NULL AND v_new_raw->>'cancelled_at' IS NOT NULL)
                   OR (COALESCE(v_old_raw->>'service_status', '') <> 'Cancelled'
                       AND v_new_raw->>'service_status' = 'Cancelled') THEN
                    v_action := 'cancel';
                ELSIF COALESCE(v_old_raw->>'payment_status', '') <> 'Voided'
                      AND v_new_raw->>'payment_status' = 'Voided' THEN
                    v_action := 'void';
                ELSIF COALESCE((v_old_raw->>'is_archived')::boolean, FALSE) = FALSE
                      AND COALESCE((v_new_raw->>'is_archived')::boolean, FALSE) = TRUE THEN
                    v_action := 'archive';
                ELSIF COALESCE((v_old_raw->>'is_archived')::boolean, FALSE) = TRUE
                      AND COALESCE((v_new_raw->>'is_archived')::boolean, FALSE) = FALSE THEN
                    v_action := 'restore';
                END IF;
            ELSIF TG_TABLE_NAME = 'materials' THEN
                IF v_old_raw->>'voided_at' IS NULL
                   AND v_new_raw->>'voided_at' IS NOT NULL THEN
                    v_action := 'void';
                END IF;
            ELSIF TG_TABLE_NAME = 'payments' THEN
                -- Only label as void if an explicit void marker is set; ordinary amount edits stay 'update'
                IF (v_old_raw->>'voided_at' IS NULL AND v_new_raw->>'voided_at' IS NOT NULL)
                   OR (lower(COALESCE(v_old_raw->>'status', '')) <> 'voided'
                       AND lower(COALESCE(v_new_raw->>'status', '')) = 'voided') THEN
                    v_action := 'void';
                END IF;
            ELSIF TG_TABLE_NAME IN ('master_services', 'profiles') THEN
                IF COALESCE((v_old_raw->>'active')::boolean, TRUE) = TRUE
                   AND COALESCE((v_new_raw->>'active')::boolean, TRUE) = FALSE THEN
                    v_action := 'deactivate';
                ELSIF COALESCE((v_old_raw->>'active')::boolean, FALSE) = FALSE
                      AND COALESCE((v_new_raw->>'active')::boolean, FALSE) = TRUE THEN
                    v_action := 'reactivate';
                END IF;
            END IF;
        END IF;

        INSERT INTO public.audit_logs (
            user_id,
            user_name,
            role,
            action,
            table_name,
            record_id,
            old_data,
            new_data
        ) VALUES (
            v_actor_id,
            v_user_name,
            v_role,
            v_action,
            TG_TABLE_NAME,
            v_record_id,
            public.sanitize_audit_jsonb(v_old_raw),
            public.sanitize_audit_jsonb(v_new_raw)
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'audit_logs trigger skipped on %.%: %', TG_TABLE_NAME, TG_OP, SQLERRM;
    END;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

-- 4. Attach AFTER INSERT OR UPDATE OR DELETE triggers to all audited tables
DROP TRIGGER IF EXISTS trg_audit_bookings ON public.bookings;
CREATE TRIGGER trg_audit_bookings
    AFTER INSERT OR UPDATE OR DELETE ON public.bookings
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

DROP TRIGGER IF EXISTS trg_audit_payments ON public.payments;
CREATE TRIGGER trg_audit_payments
    AFTER INSERT OR UPDATE OR DELETE ON public.payments
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

DROP TRIGGER IF EXISTS trg_audit_master_services ON public.master_services;
CREATE TRIGGER trg_audit_master_services
    AFTER INSERT OR UPDATE OR DELETE ON public.master_services
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

DROP TRIGGER IF EXISTS trg_audit_profiles ON public.profiles;
CREATE TRIGGER trg_audit_profiles
    AFTER INSERT OR UPDATE OR DELETE ON public.profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

DROP TRIGGER IF EXISTS trg_audit_materials ON public.materials;
CREATE TRIGGER trg_audit_materials
    AFTER INSERT OR UPDATE OR DELETE ON public.materials
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

DROP TRIGGER IF EXISTS trg_audit_module_permissions ON public.module_permissions;
CREATE TRIGGER trg_audit_module_permissions
    AFTER INSERT OR UPDATE OR DELETE ON public.module_permissions
    FOR EACH ROW
    EXECUTE FUNCTION public.log_audit_event();

-- 5. Service-role RPC for create-user Edge Function so new profile & permissions
--    are audited under the calling admin's user_id
CREATE OR REPLACE FUNCTION public.admin_insert_profile_audited(
    p_actor_id UUID,
    p_id UUID,
    p_email TEXT,
    p_display_name TEXT,
    p_role TEXT,
    p_active BOOLEAN DEFAULT TRUE,
    p_permissions JSONB DEFAULT '[]'::jsonb
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_is_active_admin BOOLEAN;
    v_perm JSONB;
BEGIN
    SELECT EXISTS (
        SELECT 1
          FROM public.profiles
         WHERE id = p_actor_id
           AND role = 'admin'
           AND active = TRUE
    ) INTO v_is_active_admin;

    IF NOT v_is_active_admin THEN
        RAISE EXCEPTION 'Forbidden: actor must be an active admin.';
    END IF;

    -- Attribute all trigger inserts in this transaction to the calling admin
    PERFORM set_config('app.audit_actor_id', p_actor_id::text, true);

    INSERT INTO public.profiles (id, email, display_name, role, active)
    VALUES (p_id, p_email, p_display_name, p_role, p_active);

    IF p_permissions IS NOT NULL AND jsonb_typeof(p_permissions) = 'array' THEN
        FOR v_perm IN SELECT * FROM jsonb_array_elements(p_permissions)
        LOOP
            INSERT INTO public.module_permissions (user_id, module, level)
            VALUES (
                p_id,
                v_perm->>'module',
                v_perm->>'level'
            );
        END LOOP;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_insert_profile_audited(UUID, UUID, TEXT, TEXT, TEXT, BOOLEAN, JSONB)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_insert_profile_audited(UUID, UUID, TEXT, TEXT, TEXT, BOOLEAN, JSONB)
    TO service_role;

-- 6. Row Level Security for audit_logs: admin read-only, no direct client writes
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

REVOKE INSERT, UPDATE, DELETE ON public.audit_logs FROM anon, authenticated;
GRANT SELECT ON public.audit_logs TO authenticated;

DROP POLICY IF EXISTS "audit_logs_select_admin" ON public.audit_logs;
CREATE POLICY "audit_logs_select_admin"
    ON public.audit_logs FOR SELECT TO authenticated
    USING (public.is_admin());

COMMIT;
