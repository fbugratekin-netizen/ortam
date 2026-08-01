import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const jsonHeaders = { 'Content-Type': 'application/json' }
const allowedTypes: Record<string, Set<string>> = {
  spotify: new Set(['artist', 'track', 'genre']),
  movies: new Set(['movie', 'director', 'movie_genre', 'keyword']),
  steam: new Set(['game', 'game_genre']),
}

type TasteItemInput = {
  item_type?: string
  external_item_id?: string
  weight?: number
  metadata?: Record<string, unknown>
}

type TasteSyncBody = {
  provider?: string
  items?: TasteItemInput[]
  sources?: Record<string, TasteItemInput[]>
  source_updated_at?: string
}

type NormalizedTasteItem = ReturnType<typeof normalizeItem> & {
  provider: string
  source_updated_at: string
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)

  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) {
      return json({ error: 'authentication_required' }, 401)
    }
    const body = await request.json() as TasteSyncBody
    const sourceUpdatedAt = normalizeDate(body.source_updated_at)
    const normalized = normalizePayload(body, sourceUpdatedAt)

    const supabaseUrl = requiredEnv('SUPABASE_URL')
    const anonKey = requiredEnv('SUPABASE_ANON_KEY')
    const serviceRoleKey = requiredEnv('SUPABASE_SERVICE_ROLE_KEY')
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const { data: authData, error: authError } = await userClient.auth.getUser()
    if (authError || !authData.user) {
      return json({ error: 'authentication_required' }, 401)
    }
    const userId = authData.user.id
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })

    // Only manual rows are replaced. Verified Spotify, Steam and TMDB rows
    // survive fallback edits and cannot be overwritten by arbitrary labels.
    const { data: stored, error: replaceError } = await admin.rpc(
      'replace_manual_taste_items',
      {
        target_user_id: userId,
        payload: normalized,
      },
    )
    if (replaceError) throw replaceError

    const { data: recalculated, error: recalcError } = await userClient.rpc(
      'recalculate_my_taste_similarity',
    )
    if (recalcError) throw recalcError

    return json({
      stored: stored ?? normalized.length,
      similarity_pairs_recalculated: recalculated ?? 0,
    }, 200)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'taste_sync_failed' },
      500,
    )
  }
})

function normalizePayload(
  body: TasteSyncBody,
  sourceUpdatedAt: string,
): NormalizedTasteItem[] {
  const groups: Array<[string, TasteItemInput[]]> = []
  if (body.sources) {
    for (const [provider, items] of Object.entries(body.sources)) {
      if (!Array.isArray(items)) throw new Error('invalid_items')
      groups.push([provider, items])
    }
  } else if (body.provider && Array.isArray(body.items)) {
    groups.push([body.provider, body.items])
  } else {
    throw new Error('invalid_items')
  }

  const unique = new Map<string, NormalizedTasteItem>()
  for (const [provider, items] of groups) {
    if (!(provider in allowedTypes)) throw new Error('unsupported_provider')
    for (const input of items) {
      const item = normalizeItem(provider, input)
      unique.set(`${provider}:${item.item_type}:${item.external_item_id}`, {
        provider,
        ...item,
        source_updated_at: sourceUpdatedAt,
      })
    }
  }
  if (unique.size > 500) throw new Error('too_many_taste_items')
  return [...unique.values()]
}

function normalizeItem(provider: string, input: TasteItemInput) {
  const itemType = input.item_type?.trim() ?? ''
  const externalItemId = input.external_item_id?.trim() ?? ''
  if (!allowedTypes[provider].has(itemType)) throw new Error('invalid_item_type')
  if (!externalItemId || externalItemId.length > 240) {
    throw new Error('invalid_external_item_id')
  }
  const weight = Number(input.weight ?? 1)
  if (!Number.isFinite(weight) || weight <= 0 || weight > 1000) {
    throw new Error('invalid_weight')
  }
  return {
    item_type: itemType,
    external_item_id: externalItemId,
    weight,
    metadata: sanitizeMetadata(input.metadata ?? {}),
  }
}

function sanitizeMetadata(metadata: Record<string, unknown>): Record<string, unknown> {
  const encoded = JSON.stringify(metadata)
  if (encoded.length > 8_000) throw new Error('metadata_too_large')
  return metadata
}

function normalizeDate(value?: string): string {
  if (!value) return new Date().toISOString()
  const parsed = new Date(value)
  if (Number.isNaN(parsed.getTime())) throw new Error('invalid_source_updated_at')
  return parsed.toISOString()
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`${name}_missing`)
  return value
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: jsonHeaders })
}
