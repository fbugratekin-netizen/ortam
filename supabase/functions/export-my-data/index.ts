import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  try {
    const authorization = req.headers.get('Authorization')
    const url = Deno.env.get('SUPABASE_URL')
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!authorization) return json({ error: 'Oturum gerekli.' }, 401)
    if (!url || !anonKey || !serviceKey) return json({ error: 'Sunucu yapılandırması eksik.' }, 500)
    const userClient = createClient(url, anonKey, { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } })
    const { data: authData, error: authError } = await userClient.auth.getUser()
    if (authError || !authData.user) return json({ error: 'Geçersiz oturum.' }, 401)
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } })
    const userId = authData.user.id
    const created = await admin.from('data_export_requests').insert({ user_id: userId }).select('id').single()
    if (created.error) throw created.error
    const own = async (table: string, column = 'user_id') => {
      const result = await admin.from(table).select('*').eq(column, userId)
      if (result.error) throw result.error
      return result.data ?? []
    }
    const memberships = await own('conversation_members')
    const conversationIds = memberships.map((row) => row.conversation_id)
    const matchMemberships = await own('match_members')
    const matchIds = matchMemberships.map((row) => row.match_id)
    const tables = ['privacy_settings', 'profile_locations', 'discovery_preferences', 'profile_photos', 'verification_requests', 'external_accounts', 'taste_items', 'taste_matching_preferences', 'profile_links', 'plan_members', 'plus_entitlements', 'plus_purchase_credentials']
    const rows = Object.fromEntries(await Promise.all(tables.map(async (table) => [table, await own(table)])))
    const [profile, messages, conversations, matches, reports, ownedPlans, blocksMade, blocksReceived] = await Promise.all([
      admin.from('profiles').select('*').eq('id', userId).maybeSingle(),
      conversationIds.length ? admin.from('messages').select('*').in('conversation_id', conversationIds) : Promise.resolve({ data: [], error: null }),
      conversationIds.length ? admin.from('conversations').select('*').in('id', conversationIds) : Promise.resolve({ data: [], error: null }),
      matchIds.length ? admin.from('matches').select('*').in('id', matchIds) : Promise.resolve({ data: [], error: null }),
      own('reports', 'reporter_id'), own('plans', 'owner_id'), own('user_blocks', 'blocker_id'), own('user_blocks', 'blocked_id'),
    ])
    for (const result of [profile, messages, conversations, matches]) if (result.error) throw result.error
    const payload = {
      schema_version: 1, exported_at: new Date().toISOString(),
      account: { id: userId, email: authData.user.email, created_at: authData.user.created_at, providers: authData.user.identities?.map((i) => i.provider) ?? [] },
      profile: profile.data, ...rows, reports, owned_plans: ownedPlans,
      blocks: { made: blocksMade, received: blocksReceived },
      conversation_memberships: memberships, conversations: conversations.data, messages: messages.data,
      match_memberships: matchMemberships, matches: matches.data,
    }
    await admin.from('data_export_requests').update({ status: 'ready', completed_at: new Date().toISOString(), expires_at: new Date(Date.now() + 86400000).toISOString() }).eq('id', created.data.id)
    return json(payload, 200)
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : 'Veri dışa aktarılamadı.' }, 500)
  }
})

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json; charset=utf-8' } })
}
