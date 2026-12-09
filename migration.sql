-- =============================================================
-- PROGEST MZ V47.5.0 — TESOURARIA INTELIGENTE
-- Sessões de caixa, fecho diário e reconciliação de movimentos
-- Executar no Supabase SQL Editor depois de backup.
-- =============================================================
BEGIN;

ALTER TABLE public.financial_transactions
  ADD COLUMN IF NOT EXISTS reconciled_at timestamptz,
  ADD COLUMN IF NOT EXISTS reconciled_by uuid REFERENCES auth.users(id),
  ADD COLUMN IF NOT EXISTS reconciliation_reference text;

CREATE INDEX IF NOT EXISTS idx_financial_transactions_reconciliation
  ON public.financial_transactions(company_id, reconciled_at, occurred_at);

CREATE TABLE IF NOT EXISTS public.treasury_cash_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES public.financial_accounts(id),
  session_date date NOT NULL DEFAULT CURRENT_DATE,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','closed')),
  opening_balance_mzn numeric(18,2) NOT NULL CHECK (opening_balance_mzn >= 0),
  expected_closing_balance_mzn numeric(18,2),
  counted_closing_balance_mzn numeric(18,2),
  difference_mzn numeric(18,2),
  opened_at timestamptz NOT NULL DEFAULT now(),
  closed_at timestamptz,
  opened_by uuid NOT NULL REFERENCES auth.users(id),
  closed_by uuid REFERENCES auth.users(id),
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT treasury_cash_session_close_values CHECK (
    (status='open' AND closed_at IS NULL AND closed_by IS NULL AND counted_closing_balance_mzn IS NULL)
    OR
    (status='closed' AND closed_at IS NOT NULL AND closed_by IS NOT NULL AND counted_closing_balance_mzn IS NOT NULL AND expected_closing_balance_mzn IS NOT NULL AND difference_mzn IS NOT NULL)
  )
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_treasury_one_open_cash_session
  ON public.treasury_cash_sessions(company_id, account_id) WHERE status='open';
CREATE INDEX IF NOT EXISTS idx_treasury_cash_sessions_company_date
  ON public.treasury_cash_sessions(company_id, session_date DESC);

ALTER TABLE public.treasury_cash_sessions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS treasury_cash_sessions_select ON public.treasury_cash_sessions;
CREATE POLICY treasury_cash_sessions_select ON public.treasury_cash_sessions
  FOR SELECT TO authenticated
  USING (public.has_company_permission(company_id,'treasury_view'));
REVOKE INSERT, UPDATE, DELETE ON public.treasury_cash_sessions FROM anon, authenticated;
GRANT SELECT ON public.treasury_cash_sessions TO authenticated;

CREATE OR REPLACE FUNCTION public.treasury_open_cash_session(
  p_company_id uuid,
  p_account_id uuid,
  p_opening_balance_mzn numeric,
  p_notes text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public
AS $$
DECLARE v_account public.financial_accounts%ROWTYPE; v_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sessão inválida.'; END IF;
  IF NOT public.has_company_permission(p_company_id,'treasury_manage') THEN RAISE EXCEPTION 'Sem permissão para gerir tesouraria.'; END IF;
  IF p_opening_balance_mzn IS NULL OR p_opening_balance_mzn<0 THEN RAISE EXCEPTION 'Saldo de abertura inválido.'; END IF;
  SELECT * INTO v_account FROM public.financial_accounts
   WHERE id=p_account_id AND company_id=p_company_id AND is_active=true FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Conta não encontrada ou inactiva.'; END IF;
  IF v_account.account_type<>'cash' OR v_account.currency_code<>'MZN' THEN
    RAISE EXCEPTION 'O fecho diário está disponível apenas para contas do tipo Caixa em MZN.';
  END IF;
  INSERT INTO public.treasury_cash_sessions(company_id,account_id,session_date,opening_balance_mzn,expected_closing_balance_mzn,opened_by,notes)
  VALUES(p_company_id,p_account_id,CURRENT_DATE,p_opening_balance_mzn,p_opening_balance_mzn,auth.uid(),NULLIF(btrim(p_notes),''))
  RETURNING id INTO v_id;
  RETURN v_id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'Já existe uma sessão de caixa aberta para esta conta. Feche-a antes de abrir outra.';
END; $$;

CREATE OR REPLACE FUNCTION public.treasury_close_cash_session(
  p_session_id uuid,
  p_counted_closing_balance_mzn numeric,
  p_notes text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public
AS $$
DECLARE v_session public.treasury_cash_sessions%ROWTYPE; v_net numeric(18,2); v_expected numeric(18,2); v_diff numeric(18,2); v_now timestamptz:=now();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sessão inválida.'; END IF;
  IF p_counted_closing_balance_mzn IS NULL OR p_counted_closing_balance_mzn<0 THEN RAISE EXCEPTION 'Valor contado inválido.'; END IF;
  SELECT * INTO v_session FROM public.treasury_cash_sessions WHERE id=p_session_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Sessão de caixa não encontrada.'; END IF;
  IF NOT public.has_company_permission(v_session.company_id,'treasury_manage') THEN RAISE EXCEPTION 'Sem permissão para fechar o caixa.'; END IF;
  IF v_session.status<>'open' THEN RAISE EXCEPTION 'Esta sessão já está fechada.'; END IF;
  SELECT COALESCE(SUM(CASE WHEN direction='in' THEN amount_mzn ELSE -amount_mzn END),0)
    INTO v_net FROM public.financial_transactions
   WHERE company_id=v_session.company_id AND account_id=v_session.account_id
     AND occurred_at>=v_session.opened_at AND occurred_at<=v_now;
  v_expected:=round(v_session.opening_balance_mzn+v_net,2);
  v_diff:=round(p_counted_closing_balance_mzn-v_expected,2);
  UPDATE public.treasury_cash_sessions SET status='closed',closed_at=v_now,closed_by=auth.uid(),
    expected_closing_balance_mzn=v_expected,counted_closing_balance_mzn=round(p_counted_closing_balance_mzn,2),
    difference_mzn=v_diff,notes=COALESCE(NULLIF(btrim(p_notes),''),notes),updated_at=v_now
   WHERE id=p_session_id;
  RETURN jsonb_build_object('success',true,'expected_closing_balance_mzn',v_expected,
    'counted_closing_balance_mzn',round(p_counted_closing_balance_mzn,2),'difference_mzn',v_diff);
END; $$;

CREATE OR REPLACE FUNCTION public.treasury_reconcile_transaction(
  p_transaction_id uuid,
  p_reference text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public
AS $$
DECLARE v_tx public.financial_transactions%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Sessão inválida.'; END IF;
  SELECT * INTO v_tx FROM public.financial_transactions WHERE id=p_transaction_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Movimento financeiro não encontrado.'; END IF;
  IF NOT public.has_company_permission(v_tx.company_id,'treasury_manage') THEN RAISE EXCEPTION 'Sem permissão para conciliar movimentos.'; END IF;
  IF v_tx.reconciled_at IS NOT NULL THEN RAISE EXCEPTION 'Este movimento já foi conciliado.'; END IF;
  UPDATE public.financial_transactions SET reconciled_at=now(),reconciled_by=auth.uid(),
    reconciliation_reference=NULLIF(btrim(p_reference),'') WHERE id=p_transaction_id;
  RETURN jsonb_build_object('success',true,'transaction_id',p_transaction_id);
END; $$;

REVOKE ALL ON FUNCTION public.treasury_open_cash_session(uuid,uuid,numeric,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.treasury_close_cash_session(uuid,numeric,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.treasury_reconcile_transaction(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.treasury_open_cash_session(uuid,uuid,numeric,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.treasury_close_cash_session(uuid,numeric,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.treasury_reconcile_transaction(uuid,text) TO authenticated;

COMMIT;

-- Verificação da migração
SELECT to_regclass('public.treasury_cash_sessions') AS cash_sessions_table,
       EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='financial_transactions' AND column_name='reconciled_at') AS reconciliation_column_exists,
       to_regprocedure('public.treasury_open_cash_session(uuid,uuid,numeric,text)') AS open_cash_function,
       to_regprocedure('public.treasury_close_cash_session(uuid,numeric,text)') AS close_cash_function,
       to_regprocedure('public.treasury_reconcile_transaction(uuid,text)') AS reconcile_function;
