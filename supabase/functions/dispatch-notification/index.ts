import { GoogleAuth } from 'npm:google-auth-library@9'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const jsonHeaders = { 'Content-Type': 'application/json' }

Deno.serve(async (request) => {
  try {
    const expectedSecret = Deno.env.get('ORTAM_WEBHOOK_SECRET')
    const suppliedSecret = request.headers.get('x-ortam-webhook-secret')
    if (!expectedSecret || suppliedSecret !== expectedSecret) {
      return json({ error: 'unauthorized' }, 401)
    }

    const body = await request.json() as {
      notification_id?: string
      record?: { id?: string }
    }
    const notificationId = body.notification_id ?? body.record?.id
    if (!notificationId) {
      return json({ error: 'notification_id_required' }, 400)
    }

    const supabaseUrl = requiredEnv('SUPABASE_URL')
    const serviceRoleKey = requiredEnv('SUPABASE_SERVICE_ROLE_KEY')
    const firebaseProjectId = requiredEnv('FIREBASE_PROJECT_ID')
    const firebaseClientEmail = requiredEnv('FIREBASE_CLIENT_EMAIL')
    const firebasePrivateKey = requiredEnv('FIREBASE_PRIVATE_KEY').replaceAll('\\n', '\n')

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })

    const { data: notification, error: notificationError } = await admin
      .from('notifications')
      .select('id,user_id,title,body,type,data')
      .eq('id', notificationId)
      .single()
    if (notificationError) throw notificationError

    const { data: tokenRows, error: tokenError } = await admin
      .from('device_tokens')
      .select('id,token')
      .eq('user_id', notification.user_id)
    if (tokenError) throw tokenError
    if (!tokenRows || tokenRows.length === 0) {
      return json({ sent: 0, reason: 'no_device_tokens' }, 200)
    }

    const auth = new GoogleAuth({
      credentials: {
        client_email: firebaseClientEmail,
        private_key: firebasePrivateKey,
      },
      scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
    })
    const accessToken = await auth.getAccessToken()
    if (!accessToken) throw new Error('firebase_access_token_missing')

    const invalidTokenIds: string[] = []
    let sent = 0
    for (const row of tokenRows) {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${firebaseProjectId}/messages:send`,
        {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${accessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token: row.token,
              notification: {
                title: notification.title,
                body: notification.body,
              },
              data: stringifyData({
                notification_id: notification.id,
                notification_type: notification.type,
                ...(notification.data ?? {}),
              }),
              android: { priority: 'high' },
              apns: { headers: { 'apns-priority': '10' } },
            },
          }),
        },
      )
      if (response.ok) {
        sent += 1
        continue
      }
      const errorBody = await response.text()
      if (
        response.status === 404 ||
        errorBody.includes('UNREGISTERED') ||
        errorBody.includes('INVALID_ARGUMENT')
      ) {
        invalidTokenIds.push(row.id)
      }
    }

    if (invalidTokenIds.length > 0) {
      await admin.from('device_tokens').delete().in('id', invalidTokenIds)
    }
    return json({ sent, invalid_tokens_removed: invalidTokenIds.length }, 200)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'push_failed' },
      500,
    )
  }
})

function requiredEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`${name}_missing`)
  return value
}

function stringifyData(input: Record<string, unknown>): Record<string, string> {
  return Object.fromEntries(
    Object.entries(input).map(([key, value]) => [
      key,
      typeof value === 'string' ? value : JSON.stringify(value),
    ]),
  )
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders,
  })
}
