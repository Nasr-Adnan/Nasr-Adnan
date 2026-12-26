DO $$
DECLARE
  v_uid uuid := '2b5a18bc-e006-4d5c-8b66-405b81d628fb';
BEGIN
  IF EXISTS (SELECT 1 FROM auth.users WHERE id = v_uid) THEN
    UPDATE auth.users
      SET encrypted_password = crypt('En@$2026', gen_salt('bf'))
      WHERE id = v_uid;
  END IF;
END $$;