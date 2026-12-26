CREATE SEQUENCE IF NOT EXISTS order_code_seq START 1;

CREATE OR REPLACE FUNCTION public.generate_order_code()
RETURNS text
LANGUAGE sql
SET search_path = public
AS $$
  SELECT 'ORD-' || lpad(nextval('order_code_seq')::text, 6, '0');
$$;