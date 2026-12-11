import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
    status, headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
  if (req.method !== 'POST') return json({ error: 'Método não permitido.' }, 405);

  try {
    const authHeader = req.headers.get('Authorization');
    if (!authHeader?.startsWith('Bearer ')) return json({ error: 'Sessão não autenticada.' }, 401);

    const url = Deno.env.get('SUPABASE_URL')!;
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')!;
    const serviceRole = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !anonKey || !serviceRole) return json({ error: 'Configuração segura da função incompleta.' }, 500);

    const callerClient = createClient(url, anonKey, { global: { headers: { Authorization: authHeader } } });
    const { data: callerData, error: callerError } = await callerClient.auth.getUser();
    if (callerError || !callerData.user) return json({ error: 'Sessão inválida ou expirada.' }, 401);

    const { data: profile, error: profileError } = await callerClient
      .from('profiles').select('system_role').eq('id', callerData.user.id).maybeSingle();
    if (profileError) return json({ error: 'Não foi possível validar o perfil administrativo.' }, 403);
    if (profile?.system_role !== 'super_admin') return json({ error: 'Apenas o Super Administrador pode redefinir senhas.' }, 403);

    const body = await req.json();
    const userId = String(body?.user_id || '').trim();
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId))
      return json({ error: 'Identificador de utilizador inválido.' }, 400);
    if (userId === callerData.user.id) return json({ error: 'Use a opção normal de alteração da sua própria senha.' }, 400);

    const admin = createClient(url, serviceRole, { auth: { autoRefreshToken: false, persistSession: false } });
    const { data: target, error: targetError } = await admin.auth.admin.getUserById(userId);
    if (targetError || !target.user) return json({ error: 'Utilizador não encontrado.' }, 404);

    // Senha aleatória forte, apresentada apenas uma vez ao Super Administrador.
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%*-_';
    const bytes = crypto.getRandomValues(new Uint8Array(20));
    const temporaryPassword = Array.from(bytes, b => alphabet[b % alphabet.length]).join('') + 'aA7!';
    const { error: updateError } = await admin.auth.admin.updateUserById(userId, {
      password: temporaryPassword,
      user_metadata: { ...(target.user.user_metadata || {}), password_reset_by_admin: true, password_reset_at: new Date().toISOString() },
    });
    if (updateError) return json({ error: 'Não foi possível actualizar a senha: ' + updateError.message }, 400);

    return json({ success: true, temporary_password: temporaryPassword,
      message: 'Senha temporária criada. Entregue-a ao utilizador por um canal privado.' });
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : 'Erro interno ao redefinir a senha.' }, 500);
  }
});
