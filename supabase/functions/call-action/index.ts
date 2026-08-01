import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const jsonHeaders = { 'Content-Type': 'application/json' }

type ProviderActionConfig = {
  key: string
  createUrl?: string
  joinUrl?: string
  endUrl?: string
  token: string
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
      action?: 'accept' | 'reject' | 'cancel' | 'end' | 'refresh'
    }
    if (!body.call_id || !['accept', 'reject', 'cancel', 'end', 'refresh'].includes(body.action ?? '')) {
      return json({ error: 'invalid_call_action' }, 400)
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
    const userId = authData.user.id
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })

    const { data: call, error: callError } = await admin
      .from('call_sessions')
      .select('id,conversation_id,caller_id,receiver_id,caller_name,receiver_name,call_type,status,provider_session_id,created_at')
      .eq('id', body.call_id)
      .maybeSingle()
    if (callError) throw callError
    if (!call) return json({ error: 'call_not_found' }, 404)
    if (call.caller_id !== userId && call.receiver_id !== userId) {
      return json({ error: 'not_call_participant' }, 403)
    }

    const terminalStatuses = ['rejected', 'missed', 'busy', 'cancelled', 'ended', 'failed']
    if (terminalStatuses.includes(call.status)) {
      return json({ error: 'call_already_closed', status: call.status }, 409)
    }
    const createdAt = Date.parse(call.created_at)
    if (['accept', 'reject'].includes(body.action ?? '') && Number.isFinite(createdAt) && Date.now() - createdAt > 2 * 60 * 1000) {
      await updateStatus(userClient, body.call_id, 'missed')
      return json({ error: 'call_expired' }, 410)
    }

    if (body.action === 'reject') {
      if (call.receiver_id !== userId) return json({ error: 'receiver_action_required' }, 403)
      await updateStatus(userClient, body.call_id, 'rejected')
      await syncCallNotification(admin, body.call_id, 'rejected')
      return json({ status: 'rejected' }, 200)
    }

    const { data: assignment, error: assignmentError } = await admin
      .from('call_provider_assignments')
      .select('provider_key,provider_room_id')
      .eq('call_id', body.call_id)
      .maybeSingle()
    if (assignmentError) throw assignmentError

    if (body.action === 'end' || body.action === 'cancel') {
      const nextStatus = body.action === 'cancel' ? 'cancelled' : 'ended'
      await updateStatus(userClient, body.call_id, nextStatus)
      await syncCallNotification(admin, body.call_id, nextStatus)
      if (assignment) {
        const config = loadProviderActionConfig(assignment.provider_key)
        if (config?.endUrl) {
          await fetch(config.endUrl, {
            method: 'POST',
            headers: {
              Authorization: `Bearer ${config.token}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({
              external_call_id: body.call_id,
              provider_session_id: assignment.provider_room_id,
            }),
          }).catch(() => undefined)
        }
      }
      return json({ status: nextStatus }, 200)
    }

    if (body.action === 'refresh') {
      if (!assignment) return json({ error: 'call_provider_assignment_missing' }, 503)
      const config = loadProviderActionConfig(assignment.provider_key)
      if (!config?.joinUrl) return json({ error: 'call_provider_join_not_configured' }, 503)
      const role = call.caller_id === userId ? 'caller' : 'receiver'
      const providerBody = await joinProvider(config, {
        callId: body.call_id,
        sessionId: assignment.provider_room_id,
        participantId: userId,
        role,
      })
      const neutralJoinUrl = buildMediaJoinUrl({
        providerSessionId: assignment.provider_room_id,
        joinToken: providerBody.join_token,
        upstreamJoinUrl: providerBody.join_url,
        callType: call.call_type,
        role,
      })
      return json({
        provider_session_id: assignment.provider_room_id,
        join_url: neutralJoinUrl,
      }, 200)
    }

    if (call.receiver_id !== userId) {
      return json({ error: 'receiver_action_required' }, 403)
    }
    if (!['ringing', 'connecting'].includes(call.status)) {
      return json({ error: 'call_not_answerable', status: call.status }, 409)
    }
    if (!assignment) return json({ error: 'call_provider_assignment_missing' }, 503)
    const config = loadProviderActionConfig(assignment.provider_key)
    if (!config?.joinUrl) return json({ error: 'call_provider_join_not_configured' }, 503)

    const providerResponse = await fetch(config.joinUrl, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${config.token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        external_call_id: body.call_id,
        provider_session_id: assignment.provider_room_id,
        participant_id: userId,
        role: 'receiver',
      }),
    })
    if (!providerResponse.ok) {
      return json({ error: `provider_join_http_${providerResponse.status}` }, 503)
    }
    const providerBody = await providerResponse.json() as {
      join_token?: string
      join_url?: string
    }
    if (!providerBody.join_token && !providerBody.join_url) {
      return json({ error: 'provider_join_response_invalid' }, 503)
    }
    const neutralJoinUrl = buildMediaJoinUrl({
      providerSessionId: assignment.provider_room_id,
      joinToken: providerBody.join_token,
      upstreamJoinUrl: providerBody.join_url,
      callType: call.call_type,
      role: 'receiver',
    })

    await updateStatus(userClient, body.call_id, 'connected')
    await syncCallNotification(admin, body.call_id, 'accepted')
    return json({
      call_id: body.call_id,
      room_id: call.conversation_id,
      peer_name: call.caller_name,
      call_type: call.call_type,
      status: 'connected',
      provider_session_id: call.provider_session_id,
      join_url: neutralJoinUrl,
    }, 200)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'call_action_failed' },
      500,
    )
  }
})

async function updateStatus(
  client: ReturnType<typeof createClient>,
  callId: string,
  status: string,
): Promise<void> {
  const { error } = await client.rpc('update_call_status', {
    target_call_id: callId,
    target_status: status,
  })
  if (error) throw error
}

async function syncCallNotification(
  admin: ReturnType<typeof createClient>,
  callId: string,
  state: string,
): Promise<void> {
  const { data: rows } = await admin
    .from('notifications')
    .select('id,data')
    .eq('type', 'incoming_call')
    .eq('data->>call_id', callId)
  for (const row of rows ?? []) {
    await admin.from('notifications').update({
      data: { ...(row.data ?? {}), action_state: state },
      read_at: new Date().toISOString(),
    }).eq('id', row.id)
  }
}

function loadProviderActionConfig(providerKey: string): ProviderActionConfig | null {
  for (const slot of ['A', 'B', 'C']) {
    const key = Deno.env.get(`CALL_PROVIDER_${slot}_KEY`)?.trim()
    if (key !== providerKey) continue
    const token = Deno.env.get(`CALL_PROVIDER_${slot}_TOKEN`)?.trim()
    if (!token) return null
    return {
      key,
      token,
      createUrl: Deno.env.get(`CALL_PROVIDER_${slot}_CREATE_URL`)?.trim(),
      joinUrl: Deno.env.get(`CALL_PROVIDER_${slot}_JOIN_URL`)?.trim(),
      endUrl: Deno.env.get(`CALL_PROVIDER_${slot}_END_URL`)?.trim(),
    }
  }
  return null
}

async function joinProvider(
  config: ProviderActionConfig,
  input: { callId: string; sessionId: string; participantId: string; role: string },
): Promise<{ join_token?: string; join_url?: string }> {
  if (!config.joinUrl) throw new Error('call_provider_join_not_configured')
  const response = await fetch(config.joinUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${config.token}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      external_call_id: input.callId,
      provider_session_id: input.sessionId,
      participant_id: input.participantId,
      role: input.role,
    }),
    signal: AbortSignal.timeout(10_000),
  })
  if (!response.ok) throw new Error(`provider_join_http_${response.status}`)
  const body = await response.json() as { join_token?: string; join_url?: string }
  if (!body.join_token && !body.join_url) throw new Error('provider_join_response_invalid')
  return body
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

function requiredEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`${name}_missing`)
  return value
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), { status, headers: jsonHeaders })
}
