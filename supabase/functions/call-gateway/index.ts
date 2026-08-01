import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const jsonHeaders = { 'Content-Type': 'application/json' }

type ProviderConfig = {
  key: string
  createUrl: string
  token: string
  healthUrl?: string
}

type ProviderHealthRow = {
  provider_key: string
  priority: number
  enabled: boolean
  healthy: boolean
  free_quota_available: boolean
  failure_count: number
  last_checked_at?: string
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)

  try {
    const authorization = request.headers.get('Authorization') ?? ''
    if (!authorization.startsWith('Bearer ')) {
      return json({ error: 'authentication_required' }, 401)
    }

    const body = await request.json() as {
      call_id?: string
      room_id?: string
      type?: 'audio' | 'video'
    }
    if (!body.call_id || !body.room_id || !['audio', 'video'].includes(body.type ?? '')) {
      return json({ error: 'invalid_call_request' }, 400)
    }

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
    const callerId = authData.user.id

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })

    const { data: memberRows, error: memberError } = await admin
      .from('conversation_members')
      .select('user_id,left_at')
      .eq('conversation_id', body.room_id)
      .is('left_at', null)
    if (memberError) throw memberError
    if (!memberRows?.some((row) => row.user_id === callerId)) {
      return json({ error: 'not_conversation_member' }, 403)
    }
    const peerRows = memberRows.filter((row) => row.user_id !== callerId)
    if (peerRows.length !== 1) {
      return json({ error: 'one_to_one_call_required' }, 409)
    }
    const receiverId = peerRows[0].user_id

    // Prevent call spam and overlapping calls. Provider rooms are never created
    // until these server-side checks pass.
    const fiveMinutesAgo = new Date(Date.now() - 5 * 60 * 1000).toISOString()
    const { count: recentCallCount, error: recentCallError } = await admin
      .from('call_sessions')
      .select('id', { count: 'exact', head: true })
      .eq('caller_id', callerId)
      .gte('created_at', fiveMinutesAgo)
    if (recentCallError) throw recentCallError
    if ((recentCallCount ?? 0) >= 5) {
      return json({ error: 'call_rate_limited' }, 429)
    }

    const activeStatuses = ['creating', 'ringing', 'connecting', 'connected']
    const { data: activeCalls, error: activeCallError } = await admin
      .from('call_sessions')
      .select('id')
      .in('status', activeStatuses)
      .or(
        `caller_id.eq.${callerId},receiver_id.eq.${callerId},caller_id.eq.${receiverId},receiver_id.eq.${receiverId}`,
      )
      .limit(1)
    if (activeCallError) throw activeCallError
    if (activeCalls && activeCalls.length > 0) {
      return json({ error: 'participant_busy' }, 409)
    }

    const { data: profileRows, error: profileError } = await admin
      .from('profiles')
      .select('id,display_name')
      .in('id', [callerId, receiverId])
    if (profileError) throw profileError
    const callerName = profileRows?.find((row) => row.id === callerId)?.display_name?.trim() || 'Kullanıcı'
    const receiverName = profileRows?.find((row) => row.id === receiverId)?.display_name?.trim() || 'Kullanıcı'

    const { data: blocked } = await admin
      .from('user_blocks')
      .select('blocker_id')
      .or(
        `and(blocker_id.eq.${callerId},blocked_id.eq.${receiverId}),and(blocker_id.eq.${receiverId},blocked_id.eq.${callerId})`,
      )
      .limit(1)
    if (blocked && blocked.length > 0) {
      return json({ error: 'call_blocked' }, 403)
    }

    const providerConfigs = loadProviderConfigs()
    if (providerConfigs.length === 0) {
      return json({ error: 'call_providers_not_configured' }, 503)
    }

    const { data: healthRows, error: healthError } = await admin
      .from('call_provider_health')
      .select('provider_key,priority,enabled,healthy,free_quota_available,failure_count,last_checked_at')
      .order('priority')
    if (healthError) throw healthError

    const normalizedHealthRows = (healthRows ?? []) as ProviderHealthRow[]
    const healthByKey = new Map<string, ProviderHealthRow>(
      normalizedHealthRows.map((row) => [row.provider_key, row]),
    )
    const ordered = providerConfigs
      .filter((provider) => {
        const health = healthByKey.get(provider.key)
        return !health || health.enabled
      })
      .sort((a, b) => providerPriority(a.key, normalizedHealthRows) - providerPriority(b.key, normalizedHealthRows))

    let lastError = 'call_provider_failed'
    for (const provider of ordered) {
      try {
        const health = healthByKey.get(provider.key)
        if (health && (!health.healthy || !health.free_quota_available)) {
          const checkedAt = Date.parse(health.last_checked_at ?? '')
          const coolingDown = Number.isFinite(checkedAt) &&
            Date.now() - checkedAt < 5 * 60 * 1000
          if (coolingDown) continue
          if (!(await probeProvider(provider))) {
            await markFailure(admin, provider.key)
            continue
          }
        }
        const response = await fetch(provider.createUrl, {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${provider.token}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            external_call_id: body.call_id,
            room_id: body.room_id,
            call_type: body.type,
            caller_id: callerId,
            receiver_id: receiverId,
          }),
          signal: AbortSignal.timeout(10_000),
        })
        if (!response.ok) {
          lastError = `provider_http_${response.status}`
          await markFailure(admin, provider.key, response.status === 402 || response.status === 429)
          continue
        }
        const providerBody = await response.json() as {
          provider_session_id?: string
          room_id?: string
          join_token?: string
          join_url?: string
        }
        const providerSessionId = providerBody.provider_session_id ?? providerBody.room_id
        if (!providerSessionId || (!providerBody.join_token && !providerBody.join_url)) {
          lastError = 'provider_response_invalid'
          await markFailure(admin, provider.key)
          continue
        }
        const neutralJoinUrl = buildMediaJoinUrl({
          providerSessionId,
          joinToken: providerBody.join_token,
          upstreamJoinUrl: providerBody.join_url,
          callType: body.type!,
          role: 'caller',
        })

        const { error: insertError } = await admin.from('call_sessions').upsert({
          id: body.call_id,
          conversation_id: body.room_id,
          caller_id: callerId,
          receiver_id: receiverId,
          caller_name: callerName,
          receiver_name: receiverName,
          call_type: body.type,
          status: 'ringing',
          provider_session_id: providerSessionId,
        }, { onConflict: 'id' })
        if (insertError) throw insertError

        const { error: assignmentError } = await admin
          .from('call_provider_assignments')
          .upsert({
            call_id: body.call_id,
            provider_key: provider.key,
            provider_room_id: providerSessionId,
          }, { onConflict: 'call_id' })
        if (assignmentError) throw assignmentError

        await admin.from('call_provider_health').upsert({
          provider_key: provider.key,
          priority: providerPriority(provider.key, normalizedHealthRows),
          enabled: true,
          healthy: true,
          free_quota_available: true,
          last_checked_at: new Date().toISOString(),
          failure_count: 0,
        })

        await admin.from('notifications').insert({
          user_id: receiverId,
          title: body.type === 'video' ? 'Gelen görüntülü arama' : 'Gelen sesli arama',
          body: `${callerName} seni arıyor.`,
          type: 'incoming_call',
          data: {
            call_id: body.call_id,
            conversation_id: body.room_id,
            actor_user_id: callerId,
            actor_name: callerName,
            call_type: body.type,
            action_route: `/chat/room/${body.room_id}`,
            action_state: 'ringing',
          },
        })

        // Provider identity is intentionally not returned to the client.
        return json({
          provider_session_id: providerSessionId,
          join_url: neutralJoinUrl,
        }, 200)
      } catch (error) {
        lastError = error instanceof Error ? error.message : 'provider_failed'
        await markFailure(admin, provider.key)
      }
    }

    await admin.from('call_sessions').upsert({
      id: body.call_id,
      conversation_id: body.room_id,
      caller_id: callerId,
      receiver_id: receiverId,
      caller_name: callerName,
      receiver_name: receiverName,
      call_type: body.type,
      status: 'failed',
      ended_at: new Date().toISOString(),
    }, { onConflict: 'id' })
    return json({ error: lastError }, 503)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'call_gateway_failed' },
      500,
    )
  }
})

function loadProviderConfigs(): ProviderConfig[] {
  const providers: ProviderConfig[] = []
  for (const slot of ['A', 'B', 'C']) {
    const key = Deno.env.get(`CALL_PROVIDER_${slot}_KEY`)?.trim()
    const createUrl = Deno.env.get(`CALL_PROVIDER_${slot}_CREATE_URL`)?.trim()
    const token = Deno.env.get(`CALL_PROVIDER_${slot}_TOKEN`)?.trim()
    const healthUrl = Deno.env.get(`CALL_PROVIDER_${slot}_HEALTH_URL`)?.trim()
    if (key && createUrl && token) providers.push({ key, createUrl, token, healthUrl })
  }
  return providers
}

async function probeProvider(provider: ProviderConfig): Promise<boolean> {
  if (!provider.healthUrl) return true
  try {
    const response = await fetch(provider.healthUrl, {
      headers: { Authorization: `Bearer ${provider.token}` },
      signal: AbortSignal.timeout(5_000),
    })
    return response.ok
  } catch (_) {
    return false
  }
}

function buildMediaJoinUrl(input: {
  providerSessionId: string
  joinToken?: string
  upstreamJoinUrl?: string
  callType: string
  role: string
}): string {
  const client = new URL(requiredEnv('CALL_MEDIA_CLIENT_URL'))
  if (client.protocol !== 'https:') throw new Error('media_client_https_required')
  const allowed = (Deno.env.get('CALL_MEDIA_ALLOWED_ORIGINS') ?? client.origin)
    .split(',').map((value) => value.trim()).filter(Boolean)
  if (!allowed.includes(client.origin)) throw new Error('media_client_origin_denied')
  const fragment = new URLSearchParams({
    session: input.providerSessionId,
    type: input.callType,
    role: input.role,
  })
  if (input.joinToken) fragment.set('token', input.joinToken)
  if (input.upstreamJoinUrl) fragment.set('upstream', input.upstreamJoinUrl)
  client.hash = fragment.toString()
  return client.toString()
}

function providerPriority(
  key: string,
  rows: ProviderHealthRow[],
): number {
  return rows.find((row) => row.provider_key === key)?.priority ?? 999
}

async function markFailure(
  admin: ReturnType<typeof createClient>,
  providerKey: string,
  quotaExhausted = false,
): Promise<void> {
  const { data } = await admin
    .from('call_provider_health')
    .select('priority,failure_count')
    .eq('provider_key', providerKey)
    .maybeSingle()
  const failures = (data?.failure_count ?? 0) + 1
  await admin.from('call_provider_health').upsert({
    provider_key: providerKey,
    priority: data?.priority ?? 999,
    enabled: true,
    healthy: failures < 3,
    free_quota_available: !quotaExhausted,
    last_checked_at: new Date().toISOString(),
    failure_count: failures,
  })
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`${name}_missing`)
  return value
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: jsonHeaders })
}
