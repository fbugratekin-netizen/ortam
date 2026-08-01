import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const jsonHeaders = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }
const encoder = new TextEncoder()

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)
  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) return json({ error: 'authentication_required' }, 401)
    const body = await request.json() as Record<string, unknown>
    const action = String(body.action ?? '')
    const provider = String(body.provider ?? '')
    if (!['spotify', 'steam'].includes(provider)) return json({ error: 'unsupported_provider' }, 400)

    const { userClient, admin, userId } = await clients(authorization)
    if (action === 'start') return await start(provider, String(body.redirect_uri ?? ''), userId, admin)
    if (action === 'complete') {
      const proof = body.proof && typeof body.proof === 'object'
        ? body.proof as Record<string, unknown>
        : {}
      return await complete(provider, String(body.state ?? ''), proof, userId, admin)
    }
    if (action === 'disconnect') {
      const { error } = await admin.from('external_accounts').delete().eq('user_id', userId).eq('provider', provider)
      if (error) throw error
      return json({ disconnected: true }, 200)
    }
    // Keep userClient creation/authentication mandatory for every action.
    void userClient
    return json({ error: 'unsupported_action' }, 400)
  } catch (error) {
    return json({ error: safeError(error) }, 500)
  }
})

async function start(provider: string, redirectUri: string, userId: string, admin: ReturnType<typeof createClient>) {
  assertRedirect(redirectUri)
  const state = randomUrlSafe(32)
  const verifier = provider === 'spotify' ? randomUrlSafe(64) : null
  const stateHash = await sha256(state)
  const { error } = await admin.from('external_auth_sessions').insert({
    user_id: userId, provider, state_hash: stateHash, pkce_verifier: verifier, redirect_uri: redirectUri,
  })
  if (error) throw error

  if (provider === 'spotify') {
    const challenge = await sha256(verifier!, true)
    const query = new URLSearchParams({
      client_id: requiredEnv('SPOTIFY_CLIENT_ID'), response_type: 'code', redirect_uri: redirectUri,
      scope: 'user-top-read', state, code_challenge_method: 'S256', code_challenge: challenge,
    })
    return json({ authorization_url: `https://accounts.spotify.com/authorize?${query}`, state }, 200)
  }
  const returnTo = new URL(redirectUri)
  returnTo.searchParams.set('state', state)
  const query = new URLSearchParams({
    'openid.ns': 'http://specs.openid.net/auth/2.0', 'openid.mode': 'checkid_setup',
    'openid.return_to': returnTo.toString(), 'openid.realm': `${returnTo.protocol}//${returnTo.host}`,
    'openid.identity': 'http://specs.openid.net/auth/2.0/identifier_select',
    'openid.claimed_id': 'http://specs.openid.net/auth/2.0/identifier_select',
  })
  return json({ authorization_url: `https://steamcommunity.com/openid/login?${query}`, state }, 200)
}

async function complete(provider: string, state: string, proof: Record<string, unknown>, userId: string, admin: ReturnType<typeof createClient>) {
  if (!state) return json({ error: 'invalid_callback' }, 400)
  const stateHash = await sha256(state)
  const { data: session, error: sessionError } = await admin.from('external_auth_sessions')
    .select('*').eq('state_hash', stateHash).eq('user_id', userId).eq('provider', provider)
    .is('consumed_at', null).gt('expires_at', new Date().toISOString()).maybeSingle()
  if (sessionError || !session) return json({ error: 'invalid_or_expired_state' }, 400)

  const identity = provider === 'spotify'
    ? await spotifyIdentity(String(proof.code ?? ''), session.redirect_uri, session.pkce_verifier)
    : await steamIdentity(proof, session.redirect_uri)

  const { data: account, error: accountError } = await admin.from('external_accounts').upsert({
    user_id: userId, provider, external_user_id: identity.id, username: identity.username,
    profile_url: identity.profileUrl, avatar_url: identity.avatarUrl, status: 'sync_pending',
    last_error_code: null, metadata: identity.metadata, updated_at: new Date().toISOString(),
  }, { onConflict: 'user_id,provider' }).select('id,provider,status,username,profile_url,avatar_url').single()
  if (accountError) throw accountError
  if (identity.credentials) {
    const { error } = await admin.from('external_account_credentials').upsert({
      account_id: account.id, ...identity.credentials, updated_at: new Date().toISOString(),
    })
    if (error) throw error
  }
  await admin.from('external_auth_sessions').update({ consumed_at: new Date().toISOString(), pkce_verifier: null }).eq('id', session.id)
  return json({ account }, 200)
}

async function spotifyIdentity(code: string, redirectUri: string, verifier: string) {
  if (!code || !verifier) throw new Error('invalid_spotify_callback')
  const response = await fetch('https://accounts.spotify.com/api/token', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: requiredEnv('SPOTIFY_CLIENT_ID'), grant_type: 'authorization_code', code, redirect_uri: redirectUri, code_verifier: verifier }),
  })
  if (!response.ok) throw new Error('spotify_token_exchange_failed')
  const token = await response.json()
  const profileResponse = await fetch('https://api.spotify.com/v1/me', { headers: { Authorization: `Bearer ${token.access_token}` } })
  if (!profileResponse.ok) throw new Error('spotify_profile_failed')
  const profile = await profileResponse.json()
  return {
    id: String(profile.id), username: String(profile.display_name ?? profile.id),
    profileUrl: profile.external_urls?.spotify ?? null, avatarUrl: profile.images?.[0]?.url ?? null,
    metadata: { country: profile.country ?? null },
    credentials: { access_token: token.access_token, refresh_token: token.refresh_token ?? null, token_type: token.token_type ?? 'Bearer', scopes: String(token.scope ?? '').split(' ').filter(Boolean), expires_at: new Date(Date.now() + Number(token.expires_in ?? 3600) * 1000).toISOString() },
  }
}

async function steamIdentity(proof: Record<string, unknown>, expectedReturnUri: string) {
  const openId = new URLSearchParams()
  for (const [key, value] of Object.entries(proof)) {
    if (!key.startsWith('openid.') || typeof value !== 'string') continue
    openId.set(key, value)
  }
  const claimedId = openId.get('openid.claimed_id') ?? ''
  const match = claimedId.match(/^https:\/\/steamcommunity\.com\/openid\/id\/(\d{17})$/)
  if (!match) throw new Error('invalid_steam_identity')
  const returnTo = openId.get('openid.return_to') ?? ''
  if (!returnTo.startsWith(expectedReturnUri)) throw new Error('invalid_steam_return_uri')
  openId.set('openid.mode', 'check_authentication')
  const verification = await fetch('https://steamcommunity.com/openid/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: openId,
  })
  if (!verification.ok || !(await verification.text()).includes('is_valid:true')) {
    throw new Error('steam_openid_verification_failed')
  }
  const id = match[1]
  const response = await fetch(`https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v2/?key=${encodeURIComponent(requiredEnv('STEAM_WEB_API_KEY'))}&steamids=${id}`)
  if (!response.ok) throw new Error('steam_profile_failed')
  const player = (await response.json()).response?.players?.[0]
  if (!player || String(player.steamid) !== id) throw new Error('steam_profile_failed')
  return { id, username: String(player.personaname ?? id), profileUrl: String(player.profileurl ?? ''), avatarUrl: player.avatarfull ?? null, metadata: { visibility_state: player.communityvisibilitystate }, credentials: null }
}

async function clients(authorization: string) {
  const url = requiredEnv('SUPABASE_URL')
  const userClient = createClient(url, requiredEnv('SUPABASE_ANON_KEY'), { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } })
  const { data, error } = await userClient.auth.getUser()
  if (error || !data.user) throw new Error('authentication_required')
  return { userClient, admin: createClient(url, requiredEnv('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } }), userId: data.user.id }
}

function assertRedirect(value: string) {
  const url = new URL(value)
  const allowed = (Deno.env.get('EXTERNAL_AUTH_REDIRECT_ORIGINS') ?? 'https://ortam.app,ortam://oauth').split(',')
  if (!allowed.some((origin) => value.startsWith(origin.trim()))) throw new Error('redirect_not_allowed')
  if (!['https:', 'ortam:'].includes(url.protocol)) throw new Error('redirect_not_allowed')
}
function randomUrlSafe(bytes: number) { const value = crypto.getRandomValues(new Uint8Array(bytes)); return btoa(String.fromCharCode(...value)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '') }
async function sha256(value: string, urlSafe = false) { const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(value))); const hex = [...hash].map((b) => b.toString(16).padStart(2, '0')).join(''); if (!urlSafe) return hex; return btoa(String.fromCharCode(...hash)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '') }
function requiredEnv(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function safeError(error: unknown) { const message = error instanceof Error ? error.message : 'external_auth_failed'; return message.includes('token') ? 'provider_authentication_failed' : message }
function json(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers: jsonHeaders }) }
