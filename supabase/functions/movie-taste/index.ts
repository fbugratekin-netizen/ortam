import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const headers = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }
type MovieSelection = { id?: number; rank?: number }
type TasteItem = { provider: 'movies'; item_type: 'movie' | 'director' | 'movie_genre' | 'keyword'; external_item_id: string; weight: number; metadata: Record<string, unknown> }

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)
  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) return json({ error: 'authentication_required' }, 401)
    const body = await request.json() as { action?: string; query?: string; selections?: MovieSelection[] }
    const url = requiredEnv('SUPABASE_URL')
    const user = createClient(url, requiredEnv('SUPABASE_ANON_KEY'), { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } })
    const { data: auth, error: authError } = await user.auth.getUser()
    if (authError || !auth.user) return json({ error: 'authentication_required' }, 401)

    if (body.action === 'search') {
      const query = String(body.query ?? '').trim()
      if (query.length < 2 || query.length > 80) return json({ error: 'invalid_query' }, 400)
      const result = await tmdb(`/search/movie?query=${encodeURIComponent(query)}&language=tr-TR&include_adult=false&page=1`)
      return json({ results: (result.results ?? []).slice(0, 15).map(publicMovie) }, 200)
    }
    if (body.action !== 'save' || !Array.isArray(body.selections)) return json({ error: 'unsupported_action' }, 400)
    const unique = [...new Map(body.selections.map((item) => [Number(item.id), item])).values()]
      .filter((item) => Number.isInteger(Number(item.id)) && Number(item.id) > 0)
      .slice(0, 20)
    const verified = await Promise.all(unique.map(async (selection, index) => {
      const id = Number(selection.id)
      const [movie, credits, keywords] = await Promise.all([
        tmdb(`/movie/${id}?language=tr-TR`),
        tmdb(`/movie/${id}/credits?language=tr-TR`),
        tmdb(`/movie/${id}/keywords`),
      ])
      if (Number(movie.id) !== id || movie.adult === true) throw new Error('invalid_movie')
      return { movie, credits, keywords, rank: Math.max(0, Math.min(19, Number(selection.rank ?? index))) }
    }))
    const items = buildItems(verified)
    const admin = createClient(url, requiredEnv('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })
    const { data: stored, error } = await admin.rpc('replace_verified_movie_taste_items', { target_user_id: auth.user.id, payload: items })
    if (error) throw error
    const { error: recalcError } = await user.rpc('recalculate_my_taste_similarity')
    if (recalcError) throw recalcError
    return json({ stored: stored ?? items.length, movies: verified.map((value) => publicMovie(value.movie)) }, 200)
  } catch (error) {
    return json({ error: safeError(error) }, 500)
  }
})

function buildItems(values: Array<Record<string, any>>): TasteItem[] {
  const byId = new Map<string, TasteItem>()
  const add = (item: TasteItem) => { const key = `${item.item_type}:${item.external_item_id}`; const current = byId.get(key); if (!current || current.weight < item.weight) byId.set(key, item) }
  for (const value of values) {
    const movie = value.movie
    const base = Math.max(25, 100 - Number(value.rank) * 3)
    add({ provider: 'movies', item_type: 'movie', external_item_id: String(movie.id), weight: base, metadata: { label: movie.title, poster_path: movie.poster_path ?? null, release_date: movie.release_date ?? null, source: 'tmdb' } })
    for (const director of (value.credits.crew ?? []).filter((person: Record<string, unknown>) => person.job === 'Director').slice(0, 2)) {
      add({ provider: 'movies', item_type: 'director', external_item_id: String(director.id), weight: base * .55, metadata: { label: director.name, source: 'tmdb' } })
    }
    for (const genre of movie.genres ?? []) {
      add({ provider: 'movies', item_type: 'movie_genre', external_item_id: String(genre.id), weight: base * .35, metadata: { label: genre.name, source: 'tmdb' } })
    }
    for (const keyword of (value.keywords.keywords ?? []).slice(0, 8)) {
      add({ provider: 'movies', item_type: 'keyword', external_item_id: String(keyword.id), weight: base * .18, metadata: { label: keyword.name, source: 'tmdb' } })
    }
  }
  return [...byId.values()]
}
async function tmdb(path: string) { const response = await fetch(`https://api.themoviedb.org/3${path}`, { headers: { Authorization: `Bearer ${requiredEnv('TMDB_READ_ACCESS_TOKEN')}`, Accept: 'application/json' } }); if (!response.ok) throw new Error(response.status === 404 ? 'movie_not_found' : 'tmdb_unavailable'); return await response.json() }
function publicMovie(movie: Record<string, any>) { return { id: Number(movie.id), title: String(movie.title ?? ''), original_title: String(movie.original_title ?? ''), release_year: String(movie.release_date ?? '').slice(0, 4), poster_url: movie.poster_path ? `https://image.tmdb.org/t/p/w342${movie.poster_path}` : null, overview: String(movie.overview ?? '') } }
function requiredEnv(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function safeError(error: unknown) { const value = error instanceof Error ? error.message : 'movie_taste_failed'; return /^[a-z0-9_]+$/.test(value) ? value : 'movie_taste_failed' }
function json(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers }) }
