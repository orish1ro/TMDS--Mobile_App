-- ============================================================================
-- Allow active users (Admin or Staff) to update ONLY their own display_name
-- in public.profiles without allowing role or active status changes.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.update_my_display_name(p_display_name TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_clean TEXT;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Unauthorized: sign in required.';
    END IF;

    v_clean := regexp_replace(trim(COALESCE(p_display_name, '')), '\s+', ' ', 'g');
    IF char_length(v_clean) < 2 OR char_length(v_clean) > 60 THEN
        RAISE EXCEPTION 'Display name must be 2 to 60 characters.';
    END IF;

    UPDATE public.profiles
       SET display_name = v_clean
     WHERE id = v_uid
       AND active = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active user profile not found.';
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.update_my_display_name(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_my_display_name(TEXT) TO authenticated;

COMMIT;
