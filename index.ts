import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' }
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'Método não permitido.' }, 405)
  try {
    const url = Deno.env.get('SUPABASE_URL')!, anon = Deno.env.get('SUPABASE_ANON_KEY')!, service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const authHeader = req.headers.get('Authorization') || ''
    const caller = createClient(url, anon, { global: { headers: { Authorization: authHeader } } })
    const { data: auth, error: authErr } = await caller.auth.getUser()
    if (authErr || !auth.user) return json({ error: 'Sessão inválida. Entre novamente.' }, 401)
    const admin = createClient(url, service)
    const { data: profile, error: profileErr } = await admin.from('profiles').select('system_role').eq('id', auth.user.id).maybeSingle()
    if (profileErr) throw profileErr
    const isSuper = profile?.system_role === 'super_admin'
    const body = await req.json()
    const action = String(body.action || ''), companyId = String(body.company_id || '')
    if (!companyId) return json({ error: 'Empresa não indicada.' }, 400)
    if (!isSuper) {
      const { data: membership, error: memberErr } = await admin.from('company_users').select('role,active').eq('company_id', companyId).eq('user_id', auth.user.id).eq('active', true).maybeSingle()
      if (memberErr) throw memberErr
      if (!membership || !['owner','admin'].includes(membership.role)) return json({ error: 'Apenas administradores da empresa ou Super Administrador podem executar esta operação.' }, 403)
    }
    if (action === 'add_existing_user') {
      const email = String(body.email || '').trim().toLowerCase()
      const role = isSuper && body.role === 'admin' ? 'admin' : 'employee'
      if (!email) return json({ error: 'Informe o email do utilizador já cadastrado.' }, 400)
      let found: any = null
      for (let page = 1; page <= 20 && !found; page++) {
        const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 })
        if (error) throw error
        found = data.users.find((u: any) => (u.email || '').toLowerCase() === email) || null
        if (data.users.length < 1000) break
      }
      if (!found) return json({ error: 'Não existe uma conta cadastrada com esse email.' }, 404)
      const { data: company, error: companyErr } = await admin.from('companies').select('id,status').eq('id', companyId).maybeSingle()
      if (companyErr) throw companyErr
      if (!company || company.status !== 'active') return json({ error: 'A empresa não existe ou não está activa.' }, 400)
      const { error } = await admin.from('company_users').upsert({ company_id: companyId, user_id: found.id, role, active: true }, { onConflict: 'company_id,user_id' })
      if (error) throw error
      return json({ message: 'Utilizador associado à empresa com sucesso.', user_id: found.id, email, role })
    }
    if (action === 'remove_user') {
      const userId = String(body.user_id || '')
      if (!userId) return json({ error: 'Utilizador não indicado.' }, 400)
      if (userId === auth.user.id) return json({ error: 'Não pode remover a sua própria associação.' }, 400)
      const { data: target } = await admin.from('company_users').select('role').eq('company_id', companyId).eq('user_id', userId).maybeSingle()
      if (!target) return json({ error: 'Associação não encontrada.' }, 404)
      if (!isSuper && ['owner','admin'].includes(target.role)) return json({ error: 'Um administrador não pode remover outro administrador ou proprietário.' }, 403)
      const { error } = await admin.from('company_users').delete().eq('company_id', companyId).eq('user_id', userId)
      if (error) throw error
      return json({ message: 'Utilizador removido desta empresa. A conta global e os dados noutras empresas foram preservados.' })
    }
    if (action === 'deactivate_company') {
      if (!isSuper) return json({ error: 'Apenas o Super Administrador pode remover/desactivar empresas.' }, 403)
      const { data: company, error: readErr } = await admin.from('companies').select('id,name,status').eq('id', companyId).maybeSingle()
      if (readErr) throw readErr
      if (!company) return json({ error: 'Empresa não encontrada.' }, 404)
      const { error } = await admin.from('companies').update({ status: 'suspended' }).eq('id', companyId)
      if (error) throw error
      return json({ message: `Empresa ${company.name} desactivada. Os dados foram preservados e podem ser recuperados pelo Super Administrador.` })
    }
    return json({ error: 'Operação desconhecida.' }, 400)
  } catch (e) { console.error(e); return json({ error: e?.message || 'Erro interno ao gerir acessos.' }, 500) }
})
