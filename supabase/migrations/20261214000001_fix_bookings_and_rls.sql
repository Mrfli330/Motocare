-- ============================================================================
-- MotoCare Supabase Migration: Perbaikan Skema Bookings & RLS Policies
-- Additive & idempotent: aman dijalankan pada database yang sudah memiliki
-- migrasi 20261207000001_initial_schema.sql.
-- ============================================================================

-- 1. Tambah kolom proposed_date pada public.bookings untuk fitur reschedule
ALTER TABLE public.bookings
  ADD COLUMN IF NOT EXISTS proposed_date TIMESTAMP WITH TIME ZONE;

-- 2. Index tambahan pada kolom relasi yang difilter RLS
CREATE INDEX IF NOT EXISTS idx_bookings_user ON public.bookings(user_id);
CREATE INDEX IF NOT EXISTS idx_bookings_motorcycle ON public.bookings(motorcycle_id);
CREATE INDEX IF NOT EXISTS idx_conversations_user ON public.conversations(user_id);
CREATE INDEX IF NOT EXISTS idx_conversations_workshop ON public.conversations(workshop_id);
CREATE INDEX IF NOT EXISTS idx_stock_transactions_workshop ON public.stock_transactions(workshop_id);
CREATE INDEX IF NOT EXISTS idx_stock_transactions_inventory ON public.stock_transactions(inventory_id);
CREATE INDEX IF NOT EXISTS idx_request_attachments_sr ON public.request_attachments(service_request_id);
CREATE INDEX IF NOT EXISTS idx_invoices_user ON public.invoices(user_id);
CREATE INDEX IF NOT EXISTS idx_invoices_workshop ON public.invoices(workshop_id);

-- 3. Bookings RLS (SELECT, INSERT, UPDATE)
DROP POLICY IF EXISTS "Users see own bookings" ON public.bookings;
CREATE POLICY "Users see own bookings"
  ON public.bookings FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Users create own bookings" ON public.bookings;
CREATE POLICY "Users create own bookings"
  ON public.bookings FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Participants update bookings" ON public.bookings;
CREATE POLICY "Participants update bookings"
  ON public.bookings FOR UPDATE TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

-- 4. Conversations RLS (SELECT, INSERT, UPDATE)
DROP POLICY IF EXISTS "Conversations visible to participants" ON public.conversations;
CREATE POLICY "Conversations visible to participants"
  ON public.conversations FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Users create own conversations" ON public.conversations;
CREATE POLICY "Users create own conversations"
  ON public.conversations FOR INSERT TO authenticated
  WITH CHECK (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Participants update conversations" ON public.conversations;
CREATE POLICY "Participants update conversations"
  ON public.conversations FOR UPDATE TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

-- 5. Stock Transactions RLS (Owner bengkel mengelola transaksi stoknya)
DROP POLICY IF EXISTS "Owner manages stock transactions" ON public.stock_transactions;
CREATE POLICY "Owner manages stock transactions"
  ON public.stock_transactions FOR ALL TO authenticated
  USING (
    workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

-- 6. Request Attachments RLS
DROP POLICY IF EXISTS "Request attachments visible to related parties" ON public.request_attachments;
CREATE POLICY "Request attachments visible to related parties"
  ON public.request_attachments FOR SELECT TO authenticated
  USING (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Users insert own request attachments" ON public.request_attachments;
CREATE POLICY "Users insert own request attachments"
  ON public.request_attachments FOR INSERT TO authenticated
  WITH CHECK (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
    )
  );

-- 7. Service Estimates & Items RLS
DROP POLICY IF EXISTS "Service estimates visible to related parties" ON public.service_estimates;
CREATE POLICY "Service estimates visible to related parties"
  ON public.service_estimates FOR SELECT TO authenticated
  USING (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages service estimates" ON public.service_estimates;
CREATE POLICY "Workshop owner manages service estimates"
  ON public.service_estimates FOR INSERT TO authenticated
  WITH CHECK (
    service_request_id IN (
      SELECT sr.id FROM public.service_requests sr
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Related parties update service estimates" ON public.service_estimates;
CREATE POLICY "Related parties update service estimates"
  ON public.service_estimates FOR UPDATE TO authenticated
  USING (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Service estimate items visible to related parties" ON public.service_estimate_items;
CREATE POLICY "Service estimate items visible to related parties"
  ON public.service_estimate_items FOR SELECT TO authenticated
  USING (
    estimate_id IN (
      SELECT se.id FROM public.service_estimates se
      JOIN public.service_requests sr ON sr.id = se.service_request_id
      WHERE sr.user_id = (SELECT auth.uid())
        OR sr.workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages service estimate items" ON public.service_estimate_items;
CREATE POLICY "Workshop owner manages service estimate items"
  ON public.service_estimate_items FOR ALL TO authenticated
  USING (
    estimate_id IN (
      SELECT se.id FROM public.service_estimates se
      JOIN public.service_requests sr ON sr.id = se.service_request_id
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    estimate_id IN (
      SELECT se.id FROM public.service_estimates se
      JOIN public.service_requests sr ON sr.id = se.service_request_id
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  );

-- 8. Repair Status History, Repair Reports & Items RLS
DROP POLICY IF EXISTS "Repair status history visible to related parties" ON public.repair_status_history;
CREATE POLICY "Repair status history visible to related parties"
  ON public.repair_status_history FOR SELECT TO authenticated
  USING (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Related parties insert repair status history" ON public.repair_status_history;
CREATE POLICY "Related parties insert repair status history"
  ON public.repair_status_history FOR INSERT TO authenticated
  WITH CHECK (
    changed_by = (SELECT auth.uid())
    AND service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Repair reports visible to related parties" ON public.repair_reports;
CREATE POLICY "Repair reports visible to related parties"
  ON public.repair_reports FOR SELECT TO authenticated
  USING (
    service_request_id IN (
      SELECT id FROM public.service_requests
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages repair reports" ON public.repair_reports;
CREATE POLICY "Workshop owner manages repair reports"
  ON public.repair_reports FOR ALL TO authenticated
  USING (
    service_request_id IN (
      SELECT sr.id FROM public.service_requests sr
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    service_request_id IN (
      SELECT sr.id FROM public.service_requests sr
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Repair report items visible to related parties" ON public.repair_report_items;
CREATE POLICY "Repair report items visible to related parties"
  ON public.repair_report_items FOR SELECT TO authenticated
  USING (
    repair_report_id IN (
      SELECT rr.id FROM public.repair_reports rr
      JOIN public.service_requests sr ON sr.id = rr.service_request_id
      WHERE sr.user_id = (SELECT auth.uid())
        OR sr.workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages repair report items" ON public.repair_report_items;
CREATE POLICY "Workshop owner manages repair report items"
  ON public.repair_report_items FOR ALL TO authenticated
  USING (
    repair_report_id IN (
      SELECT rr.id FROM public.repair_reports rr
      JOIN public.service_requests sr ON sr.id = rr.service_request_id
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    repair_report_id IN (
      SELECT rr.id FROM public.repair_reports rr
      JOIN public.service_requests sr ON sr.id = rr.service_request_id
      JOIN public.workshops w ON w.id = sr.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  );

-- 9. Invoices & Payments RLS
DROP POLICY IF EXISTS "Invoices visible to related parties" ON public.invoices;
CREATE POLICY "Invoices visible to related parties"
  ON public.invoices FOR SELECT TO authenticated
  USING (
    user_id = (SELECT auth.uid())
    OR workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages invoices" ON public.invoices;
CREATE POLICY "Workshop owner manages invoices"
  ON public.invoices FOR ALL TO authenticated
  USING (
    workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    workshop_id IN (
      SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
    )
  );

DROP POLICY IF EXISTS "Payments visible to related parties" ON public.payments;
CREATE POLICY "Payments visible to related parties"
  ON public.payments FOR SELECT TO authenticated
  USING (
    invoice_id IN (
      SELECT id FROM public.invoices
      WHERE user_id = (SELECT auth.uid())
        OR workshop_id IN (
          SELECT id FROM public.workshops WHERE owner_id = (SELECT auth.uid())
        )
    )
  );

DROP POLICY IF EXISTS "Workshop owner manages payments" ON public.payments;
CREATE POLICY "Workshop owner manages payments"
  ON public.payments FOR ALL TO authenticated
  USING (
    invoice_id IN (
      SELECT i.id FROM public.invoices i
      JOIN public.workshops w ON w.id = i.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  )
  WITH CHECK (
    invoice_id IN (
      SELECT i.id FROM public.invoices i
      JOIN public.workshops w ON w.id = i.workshop_id
      WHERE w.owner_id = (SELECT auth.uid())
    )
  );
