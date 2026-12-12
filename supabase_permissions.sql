-- ============================================================================
-- TMDS User Management & Per-Module Permissions (Phase 1)
-- ============================================================================
-- SETUP ORDER (for a fresh database):
--   1. Run supabase_schema.sql first (tables, columns, and RLS enabled).
--   2. Run this file (supabase_permissions.sql) second.
--
-- MANUAL STEPS BEFORE RUNNING:
-- 1. BACK UP YOUR DATABASE FIRST in Supabase Dashboard -> Database -> Backups.
-- 2. Replace 'REPLACE_WITH_ADMIN_EMAIL' below with the exact email address of
--    your existing admin account in Supabase Auth (auth.users).
-- 3. Run this entire script in the Supabase SQL Editor. It runs in a single
--    transaction (BEGIN ... COMMIT): if no active admin is found or any step
--    fails, everything rolls back and existing policies remain untouched.
-- 4. Confirm your admin row exists in public.profiles (role = 'admin',
--    active = true) before deploying the Edge Function or testing staff logins.
-- 5. Safe to re-run (idempotent).
--
-- OPTION A FALLBACK (if you create a user manually in Supabase Dashboard):
-- After creating the user in Authentication -> Users, copy their User UID
-- (or use their email) and run:
--   INSERT INTO public.profiles (id, email, display_name, role, active)
--   SELECT id, email, 'Staff Name', 'staff', true
--   FROM auth.users WHERE lower(email) = lower('staff@example.com')
--   ON CONFLICT (id) DO UPDATE
--     SET display_name = EXCLUDED.display_name,
--         role = EXCLUDED.role,
--         active = EXCLUDED.active;
-- ============================================================================

BEGIN;

-- 1. Tables
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT,
    display_name TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('admin', 'staff')),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.module_permissions (
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    module TEXT NOT NULL CHECK (
        module IN (
            'dashboard',
            'bookings',
            'payments',
            'archives',
            'employees',
            'materials',
            'reports',
            'services'
        )
    ),
    level TEXT NOT NULL CHECK (level IN ('none', 'view', 'edit')),
    PRIMARY KEY (user_id, module)
);

-- 2. Promote the first admin BEFORE replacing any RLS policies
DO $$
DECLARE
    -- >>> REPLACE THIS EMAIL WITH YOUR EXISTING ADMIN EMAIL <<<
    v_admin_email CONSTANT TEXT := 'tmds@gmail.com';
    v_user_id UUID;
    v_user_email TEXT;
BEGIN
    IF v_admin_email <> 'REPLACE_WITH_ADMIN_EMAIL' THEN
        SELECT id, email
          INTO v_user_id, v_user_email
          FROM auth.users
         WHERE lower(email) = lower(trim(v_admin_email))
         LIMIT 1;

        IF v_user_id IS NULL THEN
            RAISE EXCEPTION 'No auth.users account found for email "%". Create or check the user first.', v_admin_email;
        END IF;

        INSERT INTO public.profiles (id, email, display_name, role, active)
        VALUES (v_user_id, v_user_email, 'Owner / Admin', 'admin', TRUE)
        ON CONFLICT (id) DO UPDATE
            SET email = COALESCE(EXCLUDED.email, public.profiles.email),
                role = 'admin',
                active = TRUE;
    END IF;

    -- Guard: NEVER lock down RLS unless at least one active admin exists
    IF NOT EXISTS (
        SELECT 1
          FROM public.profiles
         WHERE role = 'admin' AND active = TRUE
    ) THEN
        RAISE EXCEPTION 'Aborted: no active admin exists in public.profiles. Set v_admin_email to an existing auth.users email and re-run.';
    END IF;
END $$;

-- 3. Safeguard trigger: prevent demoting, deactivating, or deleting the last active admin
CREATE OR REPLACE FUNCTION public.prevent_last_admin_loss()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_remaining_admins INTEGER;
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.role = 'admin' AND OLD.active = TRUE THEN
            SELECT COUNT(*) INTO v_remaining_admins
              FROM public.profiles
             WHERE role = 'admin' AND active = TRUE AND id <> OLD.id;
            IF v_remaining_admins = 0 THEN
                RAISE EXCEPTION 'Cannot delete the last active admin.';
            END IF;
        END IF;
        RETURN OLD;
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF OLD.role = 'admin' AND OLD.active = TRUE
           AND (NEW.role <> 'admin' OR NEW.active = FALSE) THEN
            SELECT COUNT(*) INTO v_remaining_admins
              FROM public.profiles
             WHERE role = 'admin' AND active = TRUE AND id <> OLD.id;
            IF v_remaining_admins = 0 THEN
                RAISE EXCEPTION 'Cannot demote or deactivate the last active admin.';
            END IF;
        END IF;
        RETURN NEW;
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_last_admin_loss ON public.profiles;
CREATE TRIGGER trg_prevent_last_admin_loss
    BEFORE UPDATE OR DELETE ON public.profiles
    FOR EACH ROW
    EXECUTE FUNCTION public.prevent_last_admin_loss();

-- 4. Permission helper functions (SECURITY DEFINER with fixed search_path avoids RLS recursion)
CREATE OR REPLACE FUNCTION public.is_active_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
          FROM public.profiles
         WHERE id = auth.uid()
           AND active = TRUE
    );
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
          FROM public.profiles
         WHERE id = auth.uid()
           AND role = 'admin'
           AND active = TRUE
    );
$$;

CREATE OR REPLACE FUNCTION public.has_permission(p_module TEXT, p_level TEXT)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT public.is_admin()
        OR (
            public.is_active_user()
            AND EXISTS (
                SELECT 1
                  FROM public.module_permissions mp
                 WHERE mp.user_id = auth.uid()
                   AND mp.module = p_module
                   AND (
                       (p_level = 'view' AND mp.level IN ('view', 'edit'))
                       OR (p_level = 'edit' AND mp.level = 'edit')
                   )
            )
        );
$$;

-- 5. Enable RLS on all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.module_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.materials ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.employee_payouts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.master_services ENABLE ROW LEVEL SECURITY;

-- 6. Drop old permissive policies & any prior permission policies
DROP POLICY IF EXISTS "Allow authenticated all customers" ON public.customers;
DROP POLICY IF EXISTS "Allow authenticated all employees" ON public.employees;
DROP POLICY IF EXISTS "Allow authenticated all bookings" ON public.bookings;
DROP POLICY IF EXISTS "Allow authenticated all payments" ON public.payments;
DROP POLICY IF EXISTS "Allow authenticated all materials" ON public.materials;
DROP POLICY IF EXISTS "Allow authenticated all employee payouts" ON public.employee_payouts;
DROP POLICY IF EXISTS "Allow authenticated all master services" ON public.master_services;

DROP POLICY IF EXISTS "profiles_select_self_or_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_insert_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_delete_admin" ON public.profiles;

DROP POLICY IF EXISTS "module_permissions_select_self_or_admin" ON public.module_permissions;
DROP POLICY IF EXISTS "module_permissions_insert_admin" ON public.module_permissions;
DROP POLICY IF EXISTS "module_permissions_update_admin" ON public.module_permissions;
DROP POLICY IF EXISTS "module_permissions_delete_admin" ON public.module_permissions;

DROP POLICY IF EXISTS "bookings_select_perm" ON public.bookings;
DROP POLICY IF EXISTS "bookings_insert_perm" ON public.bookings;
DROP POLICY IF EXISTS "bookings_update_perm" ON public.bookings;
DROP POLICY IF EXISTS "bookings_delete_perm" ON public.bookings;

DROP POLICY IF EXISTS "customers_select_perm" ON public.customers;
DROP POLICY IF EXISTS "customers_insert_perm" ON public.customers;
DROP POLICY IF EXISTS "customers_update_perm" ON public.customers;
DROP POLICY IF EXISTS "customers_delete_perm" ON public.customers;

DROP POLICY IF EXISTS "payments_select_perm" ON public.payments;
DROP POLICY IF EXISTS "payments_insert_perm" ON public.payments;
DROP POLICY IF EXISTS "payments_update_perm" ON public.payments;
DROP POLICY IF EXISTS "payments_delete_perm" ON public.payments;

DROP POLICY IF EXISTS "employees_select_perm" ON public.employees;
DROP POLICY IF EXISTS "employees_insert_perm" ON public.employees;
DROP POLICY IF EXISTS "employees_update_perm" ON public.employees;
DROP POLICY IF EXISTS "employees_delete_perm" ON public.employees;

DROP POLICY IF EXISTS "employee_payouts_select_perm" ON public.employee_payouts;
DROP POLICY IF EXISTS "employee_payouts_insert_perm" ON public.employee_payouts;
DROP POLICY IF EXISTS "employee_payouts_update_perm" ON public.employee_payouts;
DROP POLICY IF EXISTS "employee_payouts_delete_perm" ON public.employee_payouts;

DROP POLICY IF EXISTS "materials_select_perm" ON public.materials;
DROP POLICY IF EXISTS "materials_insert_perm" ON public.materials;
DROP POLICY IF EXISTS "materials_update_perm" ON public.materials;
DROP POLICY IF EXISTS "materials_delete_perm" ON public.materials;

DROP POLICY IF EXISTS "master_services_select_perm" ON public.master_services;
DROP POLICY IF EXISTS "master_services_insert_perm" ON public.master_services;
DROP POLICY IF EXISTS "master_services_update_perm" ON public.master_services;
DROP POLICY IF EXISTS "master_services_delete_perm" ON public.master_services;

-- 7. Create granular RLS policies

-- profiles (uses SECURITY DEFINER is_admin() so no recursion)
CREATE POLICY "profiles_select_self_or_admin"
    ON public.profiles FOR SELECT TO authenticated
    USING (auth.uid() = id OR public.is_admin());
CREATE POLICY "profiles_insert_admin"
    ON public.profiles FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "profiles_update_admin"
    ON public.profiles FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "profiles_delete_admin"
    ON public.profiles FOR DELETE TO authenticated
    USING (public.is_admin());

-- module_permissions
CREATE POLICY "module_permissions_select_self_or_admin"
    ON public.module_permissions FOR SELECT TO authenticated
    USING (auth.uid() = user_id OR public.is_admin());
CREATE POLICY "module_permissions_insert_admin"
    ON public.module_permissions FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());
CREATE POLICY "module_permissions_update_admin"
    ON public.module_permissions FOR UPDATE TO authenticated
    USING (public.is_admin()) WITH CHECK (public.is_admin());
CREATE POLICY "module_permissions_delete_admin"
    ON public.module_permissions FOR DELETE TO authenticated
    USING (public.is_admin());

-- bookings (shared by dashboard, bookings, payments, archives, reports, employees)
CREATE POLICY "bookings_select_perm"
    ON public.bookings FOR SELECT TO authenticated
    USING (
        public.has_permission('dashboard', 'view')
        OR public.has_permission('bookings', 'view')
        OR public.has_permission('payments', 'view')
        OR public.has_permission('archives', 'view')
        OR public.has_permission('reports', 'view')
        OR public.has_permission('employees', 'view')
    );
CREATE POLICY "bookings_insert_perm"
    ON public.bookings FOR INSERT TO authenticated
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );
CREATE POLICY "bookings_update_perm"
    ON public.bookings FOR UPDATE TO authenticated
    USING (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    )
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );

-- customers (same rules as bookings)
CREATE POLICY "customers_select_perm"
    ON public.customers FOR SELECT TO authenticated
    USING (
        public.has_permission('dashboard', 'view')
        OR public.has_permission('bookings', 'view')
        OR public.has_permission('payments', 'view')
        OR public.has_permission('archives', 'view')
        OR public.has_permission('reports', 'view')
        OR public.has_permission('employees', 'view')
    );
CREATE POLICY "customers_insert_perm"
    ON public.customers FOR INSERT TO authenticated
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );
CREATE POLICY "customers_update_perm"
    ON public.customers FOR UPDATE TO authenticated
    USING (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    )
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );

-- payments (same rules as bookings)
CREATE POLICY "payments_select_perm"
    ON public.payments FOR SELECT TO authenticated
    USING (
        public.has_permission('dashboard', 'view')
        OR public.has_permission('bookings', 'view')
        OR public.has_permission('payments', 'view')
        OR public.has_permission('archives', 'view')
        OR public.has_permission('reports', 'view')
        OR public.has_permission('employees', 'view')
    );
CREATE POLICY "payments_insert_perm"
    ON public.payments FOR INSERT TO authenticated
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );
CREATE POLICY "payments_update_perm"
    ON public.payments FOR UPDATE TO authenticated
    USING (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    )
    WITH CHECK (
        public.has_permission('bookings', 'edit')
        OR public.has_permission('payments', 'edit')
        OR public.has_permission('archives', 'edit')
        OR public.has_permission('employees', 'edit')
    );

-- employees (also readable by bookings edit so the worker dropdown works)
CREATE POLICY "employees_select_perm"
    ON public.employees FOR SELECT TO authenticated
    USING (
        public.has_permission('employees', 'view')
        OR public.has_permission('bookings', 'edit')
    );
CREATE POLICY "employees_insert_perm"
    ON public.employees FOR INSERT TO authenticated
    WITH CHECK (public.has_permission('employees', 'edit'));
CREATE POLICY "employees_update_perm"
    ON public.employees FOR UPDATE TO authenticated
    USING (public.has_permission('employees', 'edit'))
    WITH CHECK (public.has_permission('employees', 'edit'));

-- employee_payouts
CREATE POLICY "employee_payouts_select_perm"
    ON public.employee_payouts FOR SELECT TO authenticated
    USING (
        public.has_permission('employees', 'view')
        OR public.has_permission('archives', 'view')
    );
CREATE POLICY "employee_payouts_insert_perm"
    ON public.employee_payouts FOR INSERT TO authenticated
    WITH CHECK (public.has_permission('employees', 'edit'));
CREATE POLICY "employee_payouts_update_perm"
    ON public.employee_payouts FOR UPDATE TO authenticated
    USING (public.has_permission('employees', 'edit'))
    WITH CHECK (public.has_permission('employees', 'edit'));

-- materials (also readable by reports view because ReportsScreen sums data.materials)
CREATE POLICY "materials_select_perm"
    ON public.materials FOR SELECT TO authenticated
    USING (
        public.has_permission('materials', 'view')
        OR public.has_permission('reports', 'view')
    );
CREATE POLICY "materials_insert_perm"
    ON public.materials FOR INSERT TO authenticated
    WITH CHECK (public.has_permission('materials', 'edit'));
CREATE POLICY "materials_update_perm"
    ON public.materials FOR UPDATE TO authenticated
    USING (public.has_permission('materials', 'edit'))
    WITH CHECK (public.has_permission('materials', 'edit'));

-- master_services (also readable by bookings edit so the Service Picker works)
CREATE POLICY "master_services_select_perm"
    ON public.master_services FOR SELECT TO authenticated
    USING (
        public.has_permission('services', 'view')
        OR public.has_permission('bookings', 'edit')
    );
CREATE POLICY "master_services_insert_perm"
    ON public.master_services FOR INSERT TO authenticated
    WITH CHECK (public.has_permission('services', 'edit'));
CREATE POLICY "master_services_update_perm"
    ON public.master_services FOR UPDATE TO authenticated
    USING (public.has_permission('services', 'edit'))
    WITH CHECK (public.has_permission('services', 'edit'));

COMMIT;
