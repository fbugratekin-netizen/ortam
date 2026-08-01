import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)
  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) return json({ error: 'authentication_required' }, 401)
    const accessToken = authorization.slice(7)
    const url = requiredEnv('SUPABASE_URL')
    const userClient = createClient(url, requiredEnv('SUPABASE_ANON_KEY'), { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } })
    const { data: auth, error: authError } = await userClient.auth.getUser()
    if (authError || !auth.user) return json({ error: 'authentication_required' }, 401)
    const claims = parseVerifiedTokenPayload(accessToken)
    const sessionId = String(claims.session_id ?? '')
    if (!/^[0-9a-f-]{36}$/i.test(sessionId)) throw new Error('auth_session_id_missing')
    const body = await request.json() as { action?: string; device_id?: string; device_label?: string; platform?: string }
    const admin = createClient(url, requiredEnv('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })

    if (body.action === 'register' || body.action === 'heartbeat') {
      const deviceId = String(body.device_id ?? '')
      const label = String(body.device_label ?? '').trim().slice(0, 80)
      const platform = String(body.platform ?? 'unknown')
      if (!/^[0-9a-f-]{36}$/i.test(deviceId) || !label || !['android', 'ios', 'web', 'windows', 'macos', 'linux', 'unknown'].includes(platform)) {
        return json({ error: 'invalid_device' }, 400)
      }
      const { error } = await admin.from('account_sessions').upsert({
        user_id: auth.user.id, auth_session_id: sessionId, device_id: deviceId,
        device_label: label, platform, last_seen_at: new Date().toISOString(), revoked_at: null,
      }, { onConflict: 'user_id,auth_session_id' })
      if (error) throw error
      return json({ registered: true, auth_session_id: sessionId }, 200)
    }
    if (body.action === 'sign_out_others') {
      const { error: signOutError } = await userClient.auth.signOut({ scope: 'others' })
      if (signOutError) throw signOutError
      const { error } = await admin.from('account_sessions').update({ revoked_at: new Date().toISOString() })
        .eq('user_id', auth.user.id).neq('auth_session_id', sessionId).is('revoked_at', null)
      if (error) throw error
      return json({ signed_out_others: true }, 200)
    }
    return json({ error: 'unsupported_action' }, 400)
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : 'session_management_failed' }, 500)
  }
})

// auth.getUser above cryptographically validates the same bearer token before
// its session_id claim is read. No authorization decision uses unverified data.
function parseVerifiedTokenPayload(token: string): Record<string, unknown> {
  const part = token.split('.')[1]
  if (!part) throw new Error('invalid_access_token')
  const raw = part.replace(/-/g, '+').replace(/_/g, '/')
  const normalized = raw.padEnd(Math.ceil(raw.length / 4) * 4, '=')
  return JSON.parse(atob(normalized))
}
function requiredEnv(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function json(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers }) }
