import { GoogleAuth } from 'npm:google-auth-library@9'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405)
  const cronSecret = Deno.env.get('PLUS_SYNC_CRON_SECRET') ?? ''
  if (!cronSecret || request.headers.get('x-cron-secret') !== cronSecret) {
    return json({ error: 'forbidden' }, 403)
  }
  try {
    const auth = new GoogleAuth({
      credentials: {
        client_email: requiredEnv('GOOGLE_PLAY_CLIENT_EMAIL'),
        private_key: requiredEnv('GOOGLE_PLAY_PRIVATE_KEY').replaceAll('\\n', '\n'),
      },
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    })
    const accessToken = await auth.getAccessToken()
    if (!accessToken) throw new Error('google_play_access_token_missing')
    const admin = createClient(requiredEnv('SUPABASE_URL'), requiredEnv('SUPABASE_SERVICE_ROLE_KEY'), { auth: { persistSession: false } })
    const { data: credentials, error } = await admin.from('plus_purchase_credentials')
      .select('user_id,product_id,purchase_token').eq('store', 'google_play').limit(500)
    if (error) throw error
    let active = 0
    let revoked = 0
    for (const credential of credentials ?? []) {
      const response = await fetch(
        `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(requiredEnv('ANDROID_PACKAGE_NAME'))}/purchases/subscriptionsv2/tokens/${encodeURIComponent(credential.purchase_token)}`,
        { headers: { Authorization: `Bearer ${accessToken}` } },
      )
      if (!response.ok) {
        if ([404, 410].includes(response.status)) {
          await revoke(admin, credential.user_id, 'cancelled')
          revoked++
        }
        continue
      }
      const purchase = await response.json()
      const line = (purchase.lineItems ?? []).find((item: Record<string, unknown>) => item.productId === credential.product_id)
      const expiry = line?.expiryTime ? new Date(line.expiryTime) : null
      const state = String(purchase.subscriptionState ?? '')
      const isActive = ['SUBSCRIPTION_STATE_ACTIVE', 'SUBSCRIPTION_STATE_CANCELED'].includes(state) && expiry && expiry > new Date()
      const isGrace = state === 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' && expiry && expiry > new Date()
      const status = isActive ? 'active' : isGrace ? 'grace' : 'expired'
      await admin.from('plus_entitlements').update({ status, expires_at: expiry?.toISOString() ?? new Date().toISOString(), verified_at: new Date().toISOString(), updated_at: new Date().toISOString() }).eq('user_id', credential.user_id)
      await admin.from('plus_purchase_credentials').update({ last_verified_at: new Date().toISOString(), last_store_state: state, updated_at: new Date().toISOString() }).eq('user_id', credential.user_id)
      if (isActive || isGrace) active++; else revoked++
    }
    return json({ checked: credentials?.length ?? 0, active, revoked }, 200)
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : 'plus_sync_failed' }, 500)
  }
})

async function revoke(admin: ReturnType<typeof createClient>, userId: string, status: string) {
  await admin.from('plus_entitlements').update({ status, expires_at: new Date().toISOString(), verified_at: new Date().toISOString(), updated_at: new Date().toISOString() }).eq('user_id', userId)
}
function requiredEnv(name: string) { const value = Deno.env.get(name); if (!value) throw new Error(`${name}_missing`); return value }
function json(body: unknown, status: number) { return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' } }) }
