import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)
  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) return json({ error: 'authentication_required' }, 401)
    const body = await request.json() as { action?: string; profile_url?: string }
    const supabaseUrl = requiredEnv('SUPABASE_URL')
    const user = createClient(supabaseUrl, requiredEnv('SUPABASE_ANON_KEY'), {
      global: { headers: { Authorization: authorization } }, auth: { persistSession: false },
    })
    const { data: auth, error: authError } = await user.auth.getUser()
    if (authError || !auth.user) return json({ error: 'authentication_required' }, 401)
    const admin = createClient(supabaseUrl, requiredEnv('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })
    if (body.action === 'disconnect') {
      const { error } = await admin.from('external_accounts').delete().eq('user_id', auth.user.id).eq('provider', 'letterboxd')
      if (error) throw error
      return json({ disconnected: true }, 200)
    }
    const profileUrl = normalizeProfileUrl(String(body.profile_url ?? ''))

    // Fetching the canonical profile page proves the URL resolves to an actual
    // Letterboxd account. Letterboxd has no public OAuth/API for this use case;
    // this link is therefore never represented as an OAuth connection.
    const response = await fetch(profileUrl, {
      redirect: 'manual', headers: { 'User-Agent': 'ORTAM profile verifier/1.0' },
    })
    if (response.status >= 300 && response.status < 400) throw new Error('letterboxd_redirect_rejected')
    if (!response.ok) throw new Error(response.status === 404 ? 'letterboxd_profile_not_found' : 'letterboxd_unavailable')
    const html = await response.text()
    if (html.length > 2_000_000 || !html.toLowerCase().includes('letterboxd')) {
      throw new Error('letterboxd_profile_invalid')
    }
    const username = new URL(profileUrl).pathname.split('/').filter(Boolean)[0]
    const avatarUrl = extractMeta(html, 'og:image')
    const { data: account, error } = await admin.from('external_accounts').upsert({
      user_id: auth.user.id, provider: 'letterboxd', external_user_id: username.toLowerCase(),
      username, profile_url: profileUrl, avatar_url: avatarUrl, status: 'connected',
      last_synced_at: new Date().toISOString(), last_error_code: null,
      metadata: { connection_type: 'verified_profile_link' }, updated_at: new Date().toISOString(),
    }, { onConflict: 'user_id,provider' }).select('id,provider,status,username,profile_url,avatar_url').single()
    if (error) throw error
    return json({ account }, 200)
  } catch (error) {
    return json({ error: normalizeError(error) }, 400)
  }
})

function normalizeProfileUrl(raw: string) {
  let value = raw.trim()
  if (!/^https?:\/\//i.test(value)) value = `https://${value}`
  const url = new URL(value)
  if (url.protocol !== 'https:' || !['letterboxd.com', 'www.letterboxd.com'].includes(url.hostname.toLowerCase())) {
    throw new Error('invalid_letterboxd_url')
  }
  const segments = url.pathname.split('/').filter(Boolean)
  if (segments.length !== 1 || !/^[a-z0-9_-]{2,32}$/i.test(segments[0])) throw new Error('invalid_letterboxd_profile')
  return `https://letterboxd.com/${segments[0]}/`
}
function extractMeta(html: string, property: string) { const escaped = property.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); const a = html.match(new RegExp(`<meta[^>]+property=["']${escaped}["'][^>]+content=["']([^"']+)["']`, 'i')); const b = html.match(new RegExp(`<meta[^>]+content=["']([^"']+)["'][^>]+property=["']${escaped}["']`, 'i')); return a?.[1] ?? b?.[1] ?? null }
function requiredEnv(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function normalizeError(error: unknown) { const value = error instanceof Error ? error.message : 'letterboxd_verification_failed'; return /^[a-z0-9_]+$/.test(value) ? value : 'letterboxd_verification_failed' }
function json(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers }) }
