import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }
type Admin = ReturnType<typeof createClient>
type TasteItem = { provider: string; item_type: string; external_item_id: string; weight: number; metadata: Record<string, unknown> }

Deno.serve(async (request) => {
  if (request.method !== 'POST') return respond({ error: 'method_not_allowed' }, 405)
  let accountId: string | null = null
  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) return respond({ error: 'authentication_required' }, 401)
    const body = await request.json() as { provider?: string }
    const provider = String(body.provider ?? '')
    if (!['spotify', 'steam'].includes(provider)) return respond({ error: 'unsupported_provider' }, 400)
    const url = env('SUPABASE_URL')
    const userClient = createClient(url, env('SUPABASE_ANON_KEY'), { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } })
    const { data: auth, error: authError } = await userClient.auth.getUser()
    if (authError || !auth.user) return respond({ error: 'authentication_required' }, 401)
    const admin = createClient(url, env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })
    const { data: account, error: accountError } = await admin.from('external_accounts')
      .select('id,user_id,provider,external_user_id,status').eq('user_id', auth.user.id).eq('provider', provider).single()
    if (accountError || !account) return respond({ error: 'external_account_not_found' }, 404)
    accountId = account.id
    await admin.from('external_accounts').update({ status: 'syncing', last_error_code: null, updated_at: new Date().toISOString() }).eq('id', account.id)

    const result = provider === 'spotify'
      ? await syncSpotify(account, admin)
      : await syncSteam(account)
    if (result.privateProfile) {
      await admin.from('external_accounts').update({ status: 'private_profile', last_error_code: 'steam_profile_private', updated_at: new Date().toISOString() }).eq('id', account.id)
      return respond({ status: 'private_profile', stored: 0 }, 200)
    }
    const { data: stored, error: replaceError } = await admin.rpc('replace_external_provider_taste_items', {
      target_user_id: auth.user.id, target_provider: provider, payload: result.items,
    })
    if (replaceError) throw replaceError
    await admin.from('external_accounts').update({
      status: 'connected', last_synced_at: new Date().toISOString(), last_error_code: null,
      metadata: result.metadata, updated_at: new Date().toISOString(),
    }).eq('id', account.id)
    // Similarity recalculation runs with the authenticated user context.
    const { error: recalcError } = await userClient.rpc('recalculate_my_taste_similarity')
    if (recalcError) throw recalcError
    return respond({ status: 'connected', stored: stored ?? result.items.length }, 200)
  } catch (error) {
    const code = normalizeError(error)
    if (accountId) {
      const admin = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })
      await admin.from('external_accounts').update({ status: code === 'provider_token_expired' ? 'expired' : 'error', last_error_code: code, updated_at: new Date().toISOString() }).eq('id', accountId)
    }
    return respond({ error: code }, 500)
  }
})

async function syncSpotify(account: Record<string, unknown>, admin: Admin) {
  const { data: credentials, error } = await admin.from('external_account_credentials').select('*').eq('account_id', account.id).single()
  if (error || !credentials) throw new Error('provider_token_missing')
  let accessToken = String(credentials.access_token ?? '')
  if (!accessToken || new Date(String(credentials.expires_at ?? 0)).getTime() < Date.now() + 60_000) {
    const refresh = String(credentials.refresh_token ?? '')
    if (!refresh) throw new Error('provider_token_expired')
    const response = await fetch('https://accounts.spotify.com/api/token', {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'refresh_token', refresh_token: refresh, client_id: env('SPOTIFY_CLIENT_ID') }),
    })
    if (!response.ok) throw new Error('provider_token_expired')
    const token = await response.json()
    accessToken = String(token.access_token)
    await admin.from('external_account_credentials').update({ access_token: accessToken, refresh_token: token.refresh_token ?? refresh, expires_at: new Date(Date.now() + Number(token.expires_in ?? 3600) * 1000).toISOString(), updated_at: new Date().toISOString() }).eq('account_id', account.id)
  }
  const [artists, tracks] = await Promise.all([
    spotifyGet('/me/top/artists?limit=50&time_range=medium_term', accessToken),
    spotifyGet('/me/top/tracks?limit=50&time_range=medium_term', accessToken),
  ])
  const items: TasteItem[] = []
  const genreWeights = new Map<string, number>()
  for (const [index, artist] of (artists.items ?? []).entries()) {
    items.push({ provider: 'spotify', item_type: 'artist', external_item_id: String(artist.id), weight: rankWeight(index, 50), metadata: { label: artist.name, image_url: artist.images?.[0]?.url ?? null, source: 'spotify' } })
    for (const genre of artist.genres ?? []) genreWeights.set(String(genre), (genreWeights.get(String(genre)) ?? 0) + rankWeight(index, 50) / 10)
  }
  for (const [index, track] of (tracks.items ?? []).entries()) {
    items.push({ provider: 'spotify', item_type: 'track', external_item_id: String(track.id), weight: rankWeight(index, 35), metadata: { label: track.name, artists: (track.artists ?? []).map((a: Record<string, unknown>) => a.name), source: 'spotify' } })
  }
  for (const [genre, weight] of genreWeights) items.push({ provider: 'spotify', item_type: 'genre', external_item_id: genre.toLowerCase(), weight: Math.min(100, weight), metadata: { label: genre, source: 'spotify' } })
  return { items, privateProfile: false, metadata: { artist_count: artists.items?.length ?? 0, track_count: tracks.items?.length ?? 0 } }
}

async function syncSteam(account: Record<string, unknown>) {
  const params = new URLSearchParams({ key: env('STEAM_WEB_API_KEY'), steamid: String(account.external_user_id), include_appinfo: 'true', include_played_free_games: 'true' })
  const response = await fetch(`https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/?${params}`)
  if (response.status === 401 || response.status === 403) return { items: [] as TasteItem[], privateProfile: true, metadata: {} }
  if (!response.ok) throw new Error('steam_library_failed')
  const payload = await response.json()
  if (!payload.response || !Array.isArray(payload.response.games)) return { items: [] as TasteItem[], privateProfile: true, metadata: {} }
  const games = [...payload.response.games].sort((a, b) => Number(b.playtime_forever) - Number(a.playtime_forever)).slice(0, 100)
  const items = games.map((game) => ({ provider: 'steam', item_type: 'game', external_item_id: String(game.appid), weight: Math.max(1, Math.min(1000, Math.log1p(Number(game.playtime_forever ?? 0)) * 100)), metadata: { label: game.name ?? `Steam ${game.appid}`, playtime_minutes: Number(game.playtime_forever ?? 0), source: 'steam' } }))
  return { items, privateProfile: false, metadata: { game_count: Number(payload.response.game_count ?? games.length) } }
}

async function spotifyGet(path: string, token: string) { const response = await fetch(`https://api.spotify.com/v1${path}`, { headers: { Authorization: `Bearer ${token}` } }); if (response.status === 401) throw new Error('provider_token_expired'); if (!response.ok) throw new Error('spotify_sync_failed'); return await response.json() }
function rankWeight(index: number, base: number) { return Math.max(10, base * (1 - index / 60)) }
function env(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function normalizeError(error: unknown) { const value = error instanceof Error ? error.message : 'external_sync_failed'; return /^[a-z0-9_]+$/.test(value) ? value : 'external_sync_failed' }
function respond(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers }) }
