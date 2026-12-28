-- Run this script in the Supabase SQL Editor.
-- Row IDs are local SQLite IDs. origin_device_id keeps IDs from separate
-- offline installations distinct, and the *_origin_device_id columns scope
-- each relationship to the device that created its referenced row.

CREATE TABLE IF NOT EXISTS public.parties (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  name text NOT NULL,
  phone text,
  type text NOT NULL CHECK (type IN ('customer', 'supplier', 'both')),
  address_line1 text,
  address_line2 text,
  state_name text,
  state_code text,
  gstin text,
  udyam_no text,
  opening_balance double precision NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL,
  sync_status text NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('pending', 'synced')),
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id)
);

CREATE TABLE IF NOT EXISTS public.products (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  sku text,
  name text NOT NULL,
  unit text NOT NULL,
  default_price double precision NOT NULL CHECK (default_price >= 0),
  hsn_code text,
  gst_rate double precision NOT NULL DEFAULT 18.0 CHECK (gst_rate >= 0),
  stock_qty double precision NOT NULL DEFAULT 0,
  stock_baseline double precision NOT NULL DEFAULT 0,
  reorder_level double precision NOT NULL DEFAULT 0 CHECK (reorder_level >= 0),
  updated_at timestamptz NOT NULL,
  sync_status text NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('pending', 'synced')),
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id)
);

CREATE TABLE IF NOT EXISTS public.customer_prices (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  party_id bigint NOT NULL,
  party_origin_device_id uuid NOT NULL,
  product_id bigint NOT NULL,
  product_origin_device_id uuid NOT NULL,
  custom_price double precision NOT NULL CHECK (custom_price >= 0),
  updated_at timestamptz NOT NULL,
  is_deleted boolean NOT NULL DEFAULT false,
  sync_status text NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('pending', 'synced')),
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id),
  UNIQUE (owner_id, party_origin_device_id, party_id, product_origin_device_id, product_id),
  FOREIGN KEY (owner_id, party_origin_device_id, party_id)
    REFERENCES public.parties (owner_id, origin_device_id, id) ON DELETE CASCADE,
  FOREIGN KEY (owner_id, product_origin_device_id, product_id)
    REFERENCES public.products (owner_id, origin_device_id, id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS public.bills (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  bill_number text NOT NULL,
  bill_type text NOT NULL CHECK (bill_type IN ('purchase', 'order')),
  party_id bigint NOT NULL,
  party_origin_device_id uuid NOT NULL,
  bill_date timestamptz NOT NULL,
  total_amount double precision NOT NULL CHECK (total_amount >= 0),
  paid_amount double precision NOT NULL CHECK (paid_amount >= 0),
  status text NOT NULL,
  pdf_path text,
  delivery_note text,
  payment_terms text,
  supplier_ref text,
  other_ref text,
  buyer_order_no text,
  buyer_order_date date,
  despatch_doc_no text,
  delivery_note_date date,
  despatched_through text,
  destination text,
  terms_of_delivery text,
  subtotal double precision NOT NULL DEFAULT 0,
  cgst_amount double precision NOT NULL DEFAULT 0,
  sgst_amount double precision NOT NULL DEFAULT 0,
  round_off double precision NOT NULL DEFAULT 0,
  total_qty double precision NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL,
  is_deleted boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  sync_status text NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('pending', 'synced')),
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id),
  FOREIGN KEY (owner_id, party_origin_device_id, party_id)
    REFERENCES public.parties (owner_id, origin_device_id, id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS public.bill_items (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  bill_id bigint NOT NULL,
  bill_origin_device_id uuid NOT NULL,
  product_id bigint NOT NULL,
  product_origin_device_id uuid NOT NULL,
  qty double precision NOT NULL CHECK (qty > 0),
  unit_price double precision NOT NULL CHECK (unit_price >= 0),
  line_total double precision NOT NULL CHECK (line_total >= 0),
  hsn_code text,
  gst_rate double precision NOT NULL DEFAULT 0 CHECK (gst_rate >= 0),
  disc_pct double precision NOT NULL DEFAULT 0 CHECK (disc_pct >= 0 AND disc_pct <= 100),
  is_deleted boolean NOT NULL DEFAULT false,
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id),
  FOREIGN KEY (owner_id, bill_origin_device_id, bill_id)
    REFERENCES public.bills (owner_id, origin_device_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (owner_id, product_origin_device_id, product_id)
    REFERENCES public.products (owner_id, origin_device_id, id) ON DELETE RESTRICT
);

CREATE TABLE IF NOT EXISTS public.ledger_entries (
  owner_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  origin_device_id uuid NOT NULL,
  id bigint NOT NULL,
  party_id bigint,
  party_origin_device_id uuid,
  entry_type text NOT NULL CHECK (
    entry_type IN (
      'receivable_sale',
      'payable_purchase',
      'payment_in',
      'payment_out',
      'expense'
    )
  ),
  amount double precision NOT NULL CHECK (amount >= 0),
  reference_bill_id bigint,
  bill_origin_device_id uuid,
  notes text,
  created_at timestamptz NOT NULL,
  is_deleted boolean NOT NULL DEFAULT false,
  sync_status text NOT NULL DEFAULT 'synced'
    CHECK (sync_status IN ('pending', 'synced')),
  synced_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  PRIMARY KEY (owner_id, origin_device_id, id),
  FOREIGN KEY (owner_id, party_origin_device_id, party_id)
    REFERENCES public.parties (owner_id, origin_device_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (owner_id, bill_origin_device_id, reference_bill_id)
    REFERENCES public.bills (owner_id, origin_device_id, id) ON DELETE RESTRICT,
  CHECK ((party_id IS NULL) = (party_origin_device_id IS NULL)),
  CHECK ((reference_bill_id IS NULL) = (bill_origin_device_id IS NULL))
);

ALTER TABLE public.parties
  ADD COLUMN IF NOT EXISTS address_line1 text,
  ADD COLUMN IF NOT EXISTS address_line2 text,
  ADD COLUMN IF NOT EXISTS state_name text,
  ADD COLUMN IF NOT EXISTS state_code text,
  ADD COLUMN IF NOT EXISTS gstin text,
  ADD COLUMN IF NOT EXISTS udyam_no text,
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;
ALTER TABLE public.products
  ADD COLUMN IF NOT EXISTS hsn_code text,
  ADD COLUMN IF NOT EXISTS gst_rate double precision NOT NULL DEFAULT 18.0;
ALTER TABLE public.customer_prices
  ADD COLUMN IF NOT EXISTS is_deleted boolean NOT NULL DEFAULT false;
ALTER TABLE public.bills
  ADD COLUMN IF NOT EXISTS delivery_note text,
  ADD COLUMN IF NOT EXISTS payment_terms text,
  ADD COLUMN IF NOT EXISTS supplier_ref text,
  ADD COLUMN IF NOT EXISTS other_ref text,
  ADD COLUMN IF NOT EXISTS buyer_order_no text,
  ADD COLUMN IF NOT EXISTS buyer_order_date date,
  ADD COLUMN IF NOT EXISTS despatch_doc_no text,
  ADD COLUMN IF NOT EXISTS delivery_note_date date,
  ADD COLUMN IF NOT EXISTS despatched_through text,
  ADD COLUMN IF NOT EXISTS destination text,
  ADD COLUMN IF NOT EXISTS terms_of_delivery text,
  ADD COLUMN IF NOT EXISTS subtotal double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS cgst_amount double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS sgst_amount double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS round_off double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS total_qty double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_active boolean NOT NULL DEFAULT true;
ALTER TABLE public.bill_items
  ADD COLUMN IF NOT EXISTS hsn_code text,
  ADD COLUMN IF NOT EXISTS gst_rate double precision NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS disc_pct double precision NOT NULL DEFAULT 0;

ALTER TABLE public.bills
  ADD COLUMN IF NOT EXISTS is_deleted boolean NOT NULL DEFAULT false;
ALTER TABLE public.bill_items
  ADD COLUMN IF NOT EXISTS is_deleted boolean NOT NULL DEFAULT false;
ALTER TABLE public.ledger_entries
  ADD COLUMN IF NOT EXISTS is_deleted boolean NOT NULL DEFAULT false;

CREATE INDEX IF NOT EXISTS idx_parties_owner_name
  ON public.parties (owner_id, name);
CREATE INDEX IF NOT EXISTS idx_products_owner_name
  ON public.products (owner_id, name);
CREATE UNIQUE INDEX IF NOT EXISTS idx_products_owner_sku
  ON public.products (owner_id, sku)
  WHERE sku IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_customer_prices_owner_party
  ON public.customer_prices (owner_id, party_origin_device_id, party_id);
CREATE INDEX IF NOT EXISTS idx_customer_prices_owner_product
  ON public.customer_prices (owner_id, product_origin_device_id, product_id);
CREATE INDEX IF NOT EXISTS idx_bills_owner_party_date
  ON public.bills (owner_id, party_origin_device_id, party_id, bill_date);
CREATE INDEX IF NOT EXISTS idx_bill_items_owner_bill
  ON public.bill_items (owner_id, bill_origin_device_id, bill_id);
CREATE INDEX IF NOT EXISTS idx_ledger_entries_owner_party_created
  ON public.ledger_entries (owner_id, party_origin_device_id, party_id, created_at);
CREATE INDEX IF NOT EXISTS idx_ledger_entries_owner_bill
  ON public.ledger_entries (owner_id, bill_origin_device_id, reference_bill_id);
CREATE INDEX IF NOT EXISTS idx_sync_parties
  ON public.parties (owner_id, synced_at);
CREATE INDEX IF NOT EXISTS idx_sync_products
  ON public.products (owner_id, synced_at);
CREATE INDEX IF NOT EXISTS idx_sync_customer_prices
  ON public.customer_prices (owner_id, synced_at);
CREATE INDEX IF NOT EXISTS idx_sync_bills
  ON public.bills (owner_id, synced_at);
CREATE INDEX IF NOT EXISTS idx_sync_bill_items
  ON public.bill_items (owner_id, synced_at);
CREATE INDEX IF NOT EXISTS idx_sync_ledger_entries
  ON public.ledger_entries (owner_id, synced_at);

CREATE OR REPLACE FUNCTION public.touch_synced_at()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  NEW.synced_at := pg_catalog.now();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.sync_server_time()
RETURNS timestamptz
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT pg_catalog.now();
$$;

CREATE OR REPLACE FUNCTION public.recalculate_product_stock(
  p_owner_id uuid,
  p_origin_device_id uuid,
  p_product_id bigint
)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.products AS product
  SET stock_qty = product.stock_baseline + COALESCE((
    SELECT SUM(
      CASE bill.bill_type
        WHEN 'purchase' THEN item.qty
        ELSE -item.qty
      END
    )
    FROM public.bill_items AS item
    JOIN public.bills AS bill
      ON bill.owner_id = item.owner_id
     AND bill.origin_device_id = item.bill_origin_device_id
     AND bill.id = item.bill_id
    WHERE item.owner_id = product.owner_id
      AND item.product_origin_device_id = product.origin_device_id
      AND item.product_id = product.id
      AND item.is_deleted = false
      AND bill.is_deleted = false
  ), 0)
  WHERE product.owner_id = p_owner_id
    AND product.origin_device_id = p_origin_device_id
    AND product.id = p_product_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.recalculate_product_stock_before_write()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  NEW.stock_qty := NEW.stock_baseline + COALESCE((
    SELECT SUM(
      CASE bill.bill_type
        WHEN 'purchase' THEN item.qty
        ELSE -item.qty
      END
    )
    FROM public.bill_items AS item
    JOIN public.bills AS bill
      ON bill.owner_id = item.owner_id
     AND bill.origin_device_id = item.bill_origin_device_id
     AND bill.id = item.bill_id
    WHERE item.owner_id = NEW.owner_id
      AND item.product_origin_device_id = NEW.origin_device_id
      AND item.product_id = NEW.id
      AND item.is_deleted = false
      AND bill.is_deleted = false
  ), 0);
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.recalculate_stock_after_bill_item()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  PERFORM public.recalculate_product_stock(
    NEW.owner_id,
    NEW.product_origin_device_id,
    NEW.product_id
  );
  IF TG_OP = 'UPDATE' AND ROW(
    OLD.owner_id,
    OLD.product_origin_device_id,
    OLD.product_id
  ) IS DISTINCT FROM ROW(
    NEW.owner_id,
    NEW.product_origin_device_id,
    NEW.product_id
  ) THEN
    PERFORM public.recalculate_product_stock(
      OLD.owner_id,
      OLD.product_origin_device_id,
      OLD.product_id
    );
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.merge_product_by_sku()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF NEW.sku IS NOT NULL THEN
    UPDATE public.products
    SET name = NEW.name,
        unit = NEW.unit,
        default_price = NEW.default_price,
        stock_baseline = NEW.stock_baseline,
        reorder_level = NEW.reorder_level,
        updated_at = NEW.updated_at,
        sync_status = NEW.sync_status
    WHERE owner_id = NEW.owner_id
      AND sku = NEW.sku;
    IF FOUND THEN
      RETURN NULL;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.merge_customer_price_by_party_product()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.customer_prices
  SET custom_price = NEW.custom_price,
      updated_at = NEW.updated_at,
      sync_status = NEW.sync_status
  WHERE owner_id = NEW.owner_id
    AND party_origin_device_id = NEW.party_origin_device_id
    AND party_id = NEW.party_id
    AND product_origin_device_id = NEW.product_origin_device_id
    AND product_id = NEW.product_id;
  IF FOUND THEN
    RETURN NULL;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.touch_synced_at() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sync_server_time() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_server_time() TO authenticated;
REVOKE ALL ON FUNCTION public.recalculate_product_stock(uuid, uuid, bigint)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.recalculate_product_stock(uuid, uuid, bigint)
  TO authenticated;
REVOKE ALL ON FUNCTION public.recalculate_product_stock_before_write()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recalculate_stock_after_bill_item()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.merge_product_by_sku()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.merge_customer_price_by_party_product()
  FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE TRIGGER parties_touch_synced_at
  BEFORE UPDATE ON public.parties
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();
CREATE OR REPLACE TRIGGER products_touch_synced_at
  BEFORE UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();
CREATE OR REPLACE TRIGGER products_recalculate_stock
  BEFORE INSERT OR UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.recalculate_product_stock_before_write();
CREATE OR REPLACE TRIGGER products_merge_by_sku
  BEFORE INSERT ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.merge_product_by_sku();
CREATE OR REPLACE TRIGGER customer_prices_touch_synced_at
  BEFORE UPDATE ON public.customer_prices
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();
CREATE OR REPLACE TRIGGER customer_prices_merge_by_party_product
  BEFORE INSERT ON public.customer_prices
  FOR EACH ROW EXECUTE FUNCTION public.merge_customer_price_by_party_product();
CREATE OR REPLACE TRIGGER bills_touch_synced_at
  BEFORE UPDATE ON public.bills
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();
CREATE OR REPLACE TRIGGER bill_items_touch_synced_at
  BEFORE UPDATE ON public.bill_items
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();
CREATE OR REPLACE TRIGGER bill_items_recalculate_stock
  AFTER INSERT OR UPDATE ON public.bill_items
  FOR EACH ROW EXECUTE FUNCTION public.recalculate_stock_after_bill_item();
CREATE OR REPLACE TRIGGER ledger_entries_touch_synced_at
  BEFORE UPDATE ON public.ledger_entries
  FOR EACH ROW EXECUTE FUNCTION public.touch_synced_at();

ALTER TABLE public.parties ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_prices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bills ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bill_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ledger_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Owners can access parties" ON public.parties;
CREATE POLICY "Owners can access parties"
  ON public.parties FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Owners can access products" ON public.products;
CREATE POLICY "Owners can access products"
  ON public.products FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Owners can access customer prices" ON public.customer_prices;
CREATE POLICY "Owners can access customer prices"
  ON public.customer_prices FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Owners can access bills" ON public.bills;
CREATE POLICY "Owners can access bills"
  ON public.bills FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Owners can access bill items" ON public.bill_items;
CREATE POLICY "Owners can access bill items"
  ON public.bill_items FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Owners can access ledger entries" ON public.ledger_entries;
CREATE POLICY "Owners can access ledger entries"
  ON public.ledger_entries FOR ALL TO authenticated
  USING (owner_id = (SELECT auth.uid()))
  WITH CHECK (owner_id = (SELECT auth.uid()));

REVOKE ALL ON TABLE
  public.parties,
  public.products,
  public.customer_prices,
  public.bills,
  public.bill_items,
  public.ledger_entries
FROM anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  public.parties,
  public.products,
  public.customer_prices,
  public.bills,
  public.bill_items,
  public.ledger_entries
TO authenticated;
