-- ProGest MZ V43.0 - Gestão multifilial (migração incremental)
-- Faça backup antes de executar. Não apaga nem altera quantidades existentes.
-- O stock antigo em products.stock_quantity permanece intacto até validação e migração assistida.

BEGIN;

-- Garantir chave composta para validar que a filial pertence à mesma empresa.
CREATE UNIQUE INDEX IF NOT EXISTS branches_id_company_uidx
  ON public.branches (id, company_id);
CREATE UNIQUE INDEX IF NOT EXISTS products_id_company_uidx
  ON public.products (id, company_id);

-- Stock por filial: catálogo de produtos continua centralizado em products.
CREATE TABLE IF NOT EXISTS public.branch_stock (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  product_id uuid NOT NULL,
  quantity numeric(14,3) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  minimum_quantity numeric(14,3) NOT NULL DEFAULT 0 CHECK (minimum_quantity >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT branch_stock_branch_company_fk FOREIGN KEY (branch_id, company_id)
    REFERENCES public.branches(id, company_id) ON DELETE RESTRICT,
  CONSTRAINT branch_stock_product_company_fk FOREIGN KEY (product_id, company_id)
    REFERENCES public.products(id, company_id) ON DELETE RESTRICT,
  CONSTRAINT branch_stock_company_product_branch_uk UNIQUE (company_id, branch_id, product_id)
);

-- Associação de utilizadores a filiais. Não concede permissões de módulo por si só.
CREATE TABLE IF NOT EXISTS public.branch_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  branch_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT branch_users_branch_company_fk FOREIGN KEY (branch_id, company_id)
    REFERENCES public.branches(id, company_id) ON DELETE CASCADE,
  CONSTRAINT branch_users_company_branch_user_uk UNIQUE (company_id, branch_id, user_id)
);

-- Cabeçalho e linhas de transferência; movimentos só serão confirmados por rotina autorizada.
CREATE TABLE IF NOT EXISTS public.branch_transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  source_branch_id uuid NOT NULL,
  destination_branch_id uuid NOT NULL,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','in_transit','received','cancelled')),
  notes text,
  created_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  received_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  received_at timestamptz,
  CONSTRAINT branch_transfer_source_fk FOREIGN KEY (source_branch_id, company_id)
    REFERENCES public.branches(id, company_id) ON DELETE RESTRICT,
  CONSTRAINT branch_transfer_destination_fk FOREIGN KEY (destination_branch_id, company_id)
    REFERENCES public.branches(id, company_id) ON DELETE RESTRICT,
  CONSTRAINT branch_transfer_different_branches CHECK (source_branch_id <> destination_branch_id)
);

CREATE TABLE IF NOT EXISTS public.branch_transfer_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.companies(id) ON DELETE RESTRICT,
  transfer_id uuid NOT NULL,
  product_id uuid NOT NULL,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT branch_transfer_item_transfer_fk FOREIGN KEY (transfer_id)
    REFERENCES public.branch_transfers(id) ON DELETE CASCADE,
  CONSTRAINT branch_transfer_item_product_fk FOREIGN KEY (product_id, company_id)
    REFERENCES public.products(id, company_id) ON DELETE RESTRICT
);

-- Identificação opcional de filial nos registos operacionais existentes.
-- Mantém NULL nos registos antigos: não se presume a filial de origem.
ALTER TABLE public.sales ADD COLUMN IF NOT EXISTS branch_id uuid;
ALTER TABLE public.purchases ADD COLUMN IF NOT EXISTS branch_id uuid;
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS branch_id uuid;
ALTER TABLE public.stock_movements ADD COLUMN IF NOT EXISTS branch_id uuid;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS branch_id uuid;

-- FKs compostas para impedir associação de um registo a filial de outra empresa.
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='sales_branch_company_fk') THEN
    ALTER TABLE public.sales ADD CONSTRAINT sales_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES public.branches(id, company_id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='purchases_branch_company_fk') THEN
    ALTER TABLE public.purchases ADD CONSTRAINT purchases_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES public.branches(id, company_id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='expenses_branch_company_fk') THEN
    ALTER TABLE public.expenses ADD CONSTRAINT expenses_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES public.branches(id, company_id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='stock_movements_branch_company_fk') THEN
    ALTER TABLE public.stock_movements ADD CONSTRAINT stock_movements_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES public.branches(id, company_id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='orders_branch_company_fk') THEN
    ALTER TABLE public.orders ADD CONSTRAINT orders_branch_company_fk FOREIGN KEY (branch_id, company_id) REFERENCES public.branches(id, company_id) ON DELETE RESTRICT;
  END IF;
END $$;

ALTER TABLE public.branch_stock ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_transfers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branch_transfer_items ENABLE ROW LEVEL SECURITY;

-- Políticas conservadoras: membros consultam; administradores gerem. Não alarga acesso entre empresas.
DROP POLICY IF EXISTS branch_stock_read_company ON public.branch_stock;
CREATE POLICY branch_stock_read_company ON public.branch_stock FOR SELECT
  USING (public.is_super_admin() OR public.is_company_member(company_id));
DROP POLICY IF EXISTS branch_stock_manage_admin ON public.branch_stock;
CREATE POLICY branch_stock_manage_admin ON public.branch_stock FOR ALL
  USING (public.is_super_admin() OR public.is_company_admin(company_id))
  WITH CHECK (public.is_super_admin() OR public.is_company_admin(company_id));

DROP POLICY IF EXISTS branch_users_read_company ON public.branch_users;
CREATE POLICY branch_users_read_company ON public.branch_users FOR SELECT
  USING (public.is_super_admin() OR public.is_company_member(company_id));
DROP POLICY IF EXISTS branch_users_manage_admin ON public.branch_users;
CREATE POLICY branch_users_manage_admin ON public.branch_users FOR ALL
  USING (public.is_super_admin() OR public.is_company_admin(company_id))
  WITH CHECK (public.is_super_admin() OR public.is_company_admin(company_id));

DROP POLICY IF EXISTS branch_transfers_read_company ON public.branch_transfers;
CREATE POLICY branch_transfers_read_company ON public.branch_transfers FOR SELECT
  USING (public.is_super_admin() OR public.is_company_member(company_id));
DROP POLICY IF EXISTS branch_transfers_manage_admin ON public.branch_transfers;
CREATE POLICY branch_transfers_manage_admin ON public.branch_transfers FOR ALL
  USING (public.is_super_admin() OR public.is_company_admin(company_id))
  WITH CHECK (public.is_super_admin() OR public.is_company_admin(company_id));

DROP POLICY IF EXISTS branch_transfer_items_read_company ON public.branch_transfer_items;
CREATE POLICY branch_transfer_items_read_company ON public.branch_transfer_items FOR SELECT
  USING (public.is_super_admin() OR public.is_company_member(company_id));
DROP POLICY IF EXISTS branch_transfer_items_manage_admin ON public.branch_transfer_items;
CREATE POLICY branch_transfer_items_manage_admin ON public.branch_transfer_items FOR ALL
  USING (public.is_super_admin() OR public.is_company_admin(company_id))
  WITH CHECK (public.is_super_admin() OR public.is_company_admin(company_id));

CREATE INDEX IF NOT EXISTS branch_stock_branch_idx ON public.branch_stock(company_id, branch_id);
CREATE INDEX IF NOT EXISTS branch_users_user_idx ON public.branch_users(company_id, user_id) WHERE active;
CREATE INDEX IF NOT EXISTS branch_transfers_created_idx ON public.branch_transfers(company_id, created_at DESC);
CREATE INDEX IF NOT EXISTS sales_branch_idx ON public.sales(company_id, branch_id);
CREATE INDEX IF NOT EXISTS purchases_branch_idx ON public.purchases(company_id, branch_id);
CREATE INDEX IF NOT EXISTS expenses_branch_idx ON public.expenses(company_id, branch_id);
CREATE INDEX IF NOT EXISTS stock_movements_branch_idx ON public.stock_movements(company_id, branch_id);
CREATE INDEX IF NOT EXISTS orders_branch_idx ON public.orders(company_id, branch_id);

COMMIT;

-- IMPORTANTE:
-- 1) Esta migração não copia products.stock_quantity para branch_stock.
-- 2) Registos históricos ficam com branch_id NULL para não inventar a filial de origem.
-- 3) A gestão/recepção de transferências e a baixa/entrada automática de stock exigem RPC
--    transaccional adicional e validação de autorização por filial; não confirmar transferências
--    manualmente alterando apenas o status.
-- 4) Antes de activar operação diária, definir a filial principal e efectuar reconciliação física.
