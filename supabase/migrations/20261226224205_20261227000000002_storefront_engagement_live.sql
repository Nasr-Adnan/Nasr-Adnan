-- Storefront engagement RPCs: announcements, saved products (wishlist), persistent cart.

CREATE TABLE IF NOT EXISTS public.storefront_announcements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  title text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 120),
  content text CHECK (content IS NULL OR char_length(content) <= 600),
  href text CHECK (
    href IS NULL OR
    (left(href, 1) = '/' AND left(href, 2) <> '//') OR
    (href LIKE 'https://%' AND char_length(href) > 8 AND href !~ '[[:space:]]')
  ),
  color text NOT NULL DEFAULT '#B99347' CHECK (color ~ '^#[0-9A-Fa-f]{6}$'),
  priority integer NOT NULL DEFAULT 100 CHECK (priority BETWEEN 0 AND 10000),
  is_active boolean NOT NULL DEFAULT true,
  starts_at timestamptz,
  ends_at timestamptz,
  audience text NOT NULL DEFAULT 'all' CHECK (audience IN ('all', 'customers', 'staff')),
  created_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  updated_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (starts_at IS NULL OR ends_at IS NULL OR ends_at > starts_at)
);
ALTER TABLE public.storefront_announcements ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.storefront_announcements FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.storefront_announcements TO service_role;

CREATE OR REPLACE FUNCTION public.get_storefront_announcements()
RETURNS TABLE (id uuid, title text, content text, href text, color text, priority integer, starts_at timestamptz, ends_at timestamptz, audience text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_organization_id uuid := public.public_storefront_organization_id();
BEGIN
  IF v_organization_id IS NULL THEN RETURN; END IF;
  RETURN QUERY
  SELECT a.id,a.title,a.content,a.href,a.color,a.priority,a.starts_at,a.ends_at,a.audience
  FROM public.storefront_announcements AS a
  WHERE a.organization_id=v_organization_id AND a.is_active=true
    AND (a.starts_at IS NULL OR a.starts_at<=pg_catalog.now())
    AND (a.ends_at IS NULL OR a.ends_at>pg_catalog.now())
    AND a.audience IN ('all','customers')
  ORDER BY a.priority ASC,a.created_at DESC,a.id LIMIT 10;
END
$function$;

CREATE OR REPLACE FUNCTION public.get_admin_storefront_announcements()
RETURNS TABLE (id uuid,title text,content text,href text,color text,priority integer,is_active boolean,starts_at timestamptz,ends_at timestamptz,audience text,created_at timestamptz,updated_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE v_organization_id uuid:=public.current_organization_id();
BEGIN
  IF auth.uid() IS NULL OR v_organization_id IS NULL OR NOT public.is_staff() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Storefront announcement management requires an active admin or manager';
  END IF;
  RETURN QUERY SELECT a.id,a.title,a.content,a.href,a.color,a.priority,a.is_active,a.starts_at,a.ends_at,a.audience,a.created_at,a.updated_at
  FROM public.storefront_announcements AS a WHERE a.organization_id=v_organization_id ORDER BY a.priority ASC,a.created_at DESC,a.id;
END
$function$;

CREATE OR REPLACE FUNCTION public.save_storefront_announcement(
  p_announcement_id uuid,p_title text,p_content text,p_href text,p_color text,p_priority integer,p_is_active boolean,
  p_starts_at timestamptz,p_ends_at timestamptz,p_audience text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_organization_id uuid:=public.current_organization_id();
  v_profile_id uuid:=public.current_profile_id();
  v_title text:=btrim(coalesce(p_title,''));
  v_content text:=nullif(btrim(coalesce(p_content,'')),'');
  v_href text:=nullif(btrim(coalesce(p_href,'')),'');
  v_id uuid:=p_announcement_id;
  v_old jsonb; v_new jsonb; v_action text; v_row public.storefront_announcements%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR v_organization_id IS NULL OR NOT public.is_staff() THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Storefront announcement writes require an active admin or manager';
  END IF;
  IF char_length(v_title) NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Announcement title must contain 1 to 120 characters'; END IF;
  IF p_audience IS NULL OR p_audience NOT IN ('all','customers','staff') THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Announcement audience is not supported'; END IF;
  IF v_id IS NULL THEN
    INSERT INTO public.storefront_announcements(organization_id,title,content,href,color,priority,is_active,starts_at,ends_at,audience,created_by,updated_by)
    VALUES(v_organization_id,v_title,v_content,v_href,p_color,p_priority,coalesce(p_is_active,false),p_starts_at,p_ends_at,p_audience,v_profile_id,v_profile_id)
    RETURNING * INTO v_row;
    v_id:=v_row.id; v_action:='storefront_announcement.created';
  ELSE
    SELECT pg_catalog.to_jsonb(a) INTO v_old FROM public.storefront_announcements AS a
    WHERE a.id=v_id AND a.organization_id=v_organization_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Announcement not found for this organization'; END IF;
    UPDATE public.storefront_announcements AS a SET title=v_title,content=v_content,href=v_href,color=p_color,priority=p_priority,
      is_active=coalesce(p_is_active,false),starts_at=p_starts_at,ends_at=p_ends_at,audience=p_audience,
      updated_by=v_profile_id,updated_at=pg_catalog.now()
    WHERE a.id=v_id AND a.organization_id=v_organization_id RETURNING a.* INTO v_row;
    v_action:='storefront_announcement.updated';
  END IF;
  v_new:=pg_catalog.to_jsonb(v_row);
  INSERT INTO public.audit_logs(organization_id,actor_id,action,entity_type,entity_id,old_value,new_value)
  VALUES(v_organization_id,v_profile_id,v_action,'storefront_announcement',v_id,v_old,v_new);
  RETURN v_id;
END
$function$;

REVOKE ALL ON FUNCTION public.get_storefront_announcements() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_storefront_announcements() TO anon,authenticated;
REVOKE ALL ON FUNCTION public.get_admin_storefront_announcements() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_admin_storefront_announcements() TO authenticated;
REVOKE ALL ON FUNCTION public.save_storefront_announcement(uuid,text,text,text,text,integer,boolean,timestamptz,timestamptz,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.save_storefront_announcement(uuid,text,text,text,text,integer,boolean,timestamptz,timestamptz,text) TO authenticated;

-- Saved products (wishlist)
CREATE TABLE IF NOT EXISTS public.storefront_saved_products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  profile_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT storefront_saved_products_one_per_profile_product
    UNIQUE (organization_id, profile_id, product_id)
);
ALTER TABLE public.storefront_saved_products ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.storefront_saved_products FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.storefront_saved_products TO service_role;

CREATE OR REPLACE FUNCTION public.list_storefront_saved_products()
RETURNS uuid[]
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_profile_id uuid;
  v_organization_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'Authentication required';
  END IF;
  SELECT p.id, p.organization_id INTO v_profile_id, v_organization_id
  FROM public.profiles AS p
  WHERE p.auth_user_id = auth.uid() AND p.is_active = true
  LIMIT 1;
  IF v_profile_id IS NULL OR v_organization_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'An active tenant profile is required';
  END IF;
  RETURN COALESCE(
    ARRAY(
      SELECT s.product_id
      FROM public.storefront_saved_products AS s
      JOIN public.products AS p ON p.id = s.product_id
       AND p.organization_id = v_organization_id AND p.status = 'active'
      WHERE s.organization_id = v_organization_id AND s.profile_id = v_profile_id
      ORDER BY s.created_at DESC, s.product_id
    ),
    ARRAY[]::uuid[]
  );
END
$function$;

CREATE OR REPLACE FUNCTION public.set_storefront_saved_product(
  p_product_id uuid,
  p_saved boolean
)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_profile_id uuid;
  v_organization_id uuid;
  v_changed boolean := false;
  v_rows integer := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'Authentication required';
  END IF;
  IF p_product_id IS NULL OR p_saved IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Product and saved state are required';
  END IF;
  SELECT p.id, p.organization_id INTO v_profile_id, v_organization_id
  FROM public.profiles AS p
  WHERE p.auth_user_id = auth.uid() AND p.is_active = true
  LIMIT 1;
  IF v_profile_id IS NULL OR v_organization_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'An active tenant profile is required';
  END IF;
  IF p_saved THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.products AS p
      WHERE p.id = p_product_id AND p.organization_id = v_organization_id AND p.status = 'active'
    ) THEN
      RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'Product is not available in this storefront tenant';
    END IF;
    INSERT INTO public.storefront_saved_products(organization_id, profile_id, product_id)
    VALUES (v_organization_id, v_profile_id, p_product_id)
    ON CONFLICT (organization_id, profile_id, product_id) DO NOTHING;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_changed := v_rows > 0;
  ELSE
    DELETE FROM public.storefront_saved_products
    WHERE organization_id = v_organization_id AND profile_id = v_profile_id AND product_id = p_product_id;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_changed := v_rows > 0;
  END IF;
  RETURN jsonb_build_object('product_id', p_product_id, 'saved', p_saved, 'changed', v_changed);
END
$function$;

REVOKE ALL ON FUNCTION public.list_storefront_saved_products() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.list_storefront_saved_products() TO authenticated;
REVOKE ALL ON FUNCTION public.set_storefront_saved_product(uuid, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_storefront_saved_product(uuid, boolean) TO authenticated;

-- Persistent customer cart
CREATE TABLE IF NOT EXISTS public.customer_carts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  customer_id uuid NOT NULL REFERENCES public.customers(id) ON DELETE CASCADE,
  items jsonb NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT customer_carts_one_per_customer UNIQUE (customer_id)
);
ALTER TABLE public.customer_carts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.customer_carts FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.customer_carts TO service_role;

CREATE OR REPLACE FUNCTION public.get_customer_cart()
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_customer_id uuid := public.current_customer_id();
  v_items jsonb;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'Authentication required';
  END IF;
  IF v_customer_id IS NULL THEN
    RETURN jsonb_build_object('items', '[]'::jsonb);
  END IF;
  SELECT c.items INTO v_items FROM public.customer_carts c WHERE c.customer_id = v_customer_id;
  RETURN jsonb_build_object('items', COALESCE(v_items, '[]'::jsonb));
END
$function$;

CREATE OR REPLACE FUNCTION public.sync_customer_cart(p_items jsonb)
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
DECLARE
  v_customer_id uuid := public.current_customer_id();
  v_organization_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '28000', MESSAGE = 'Authentication required';
  END IF;
  IF v_customer_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'A linked customer account is required';
  END IF;
  IF jsonb_typeof(p_items) <> 'array' THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Cart items must be an array';
  END IF;
  SELECT organization_id INTO v_organization_id FROM public.customers WHERE id = v_customer_id;
  INSERT INTO public.customer_carts (organization_id, customer_id, items)
  VALUES (v_organization_id, v_customer_id, p_items)
  ON CONFLICT (customer_id) DO UPDATE
    SET items = EXCLUDED.items, updated_at = pg_catalog.now();
  RETURN jsonb_build_object('items', p_items);
END
$function$;

REVOKE ALL ON FUNCTION public.get_customer_cart() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_customer_cart() TO authenticated;
REVOKE ALL ON FUNCTION public.sync_customer_cart(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_customer_cart(jsonb) TO authenticated;