import { GoogleAuth } from 'npm:google-auth-library@9'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  try {
    const authorization = request.headers.get('Authorization')
    if (!authorization) return json({ error: 'Oturum gerekli.' }, 401)

    const supabaseUrl = requiredEnv('SUPABASE_URL')
    const anonKey = requiredEnv('SUPABASE_ANON_KEY')
    const serviceRoleKey = requiredEnv('SUPABASE_SERVICE_ROLE_KEY')
    const packageName = requiredEnv('ANDROID_PACKAGE_NAME')
    const clientEmail = requiredEnv('GOOGLE_PLAY_CLIENT_EMAIL')
    const privateKey = requiredEnv('GOOGLE_PLAY_PRIVATE_KEY').replaceAll('\\n', '\n')

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false },
    })
    const { data: userData, error: userError } = await userClient.auth.getUser()
    if (userError || !userData.user) return json({ error: 'Geçersiz oturum.' }, 401)

    const payload = await request.json() as {
      purchaseToken?: string
      productId?: string
    }
    const purchaseToken = payload.purchaseToken?.trim()
    const productId = payload.productId?.trim()
    const monthlyId = Deno.env.get('PLUS_MONTHLY_PRODUCT_ID') ?? 'ortam_plus_monthly'
    const yearlyId = Deno.env.get('PLUS_YEARLY_PRODUCT_ID') ?? 'ortam_plus_yearly'
    if (!purchaseToken || !productId || ![monthlyId, yearlyId].includes(productId)) {
      return json({ error: 'Geçersiz satın alma verisi.' }, 400)
    }

    const auth = new GoogleAuth({
      credentials: { client_email: clientEmail, private_key: privateKey },
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    })
    const accessToken = await auth.getAccessToken()
    if (!accessToken) throw new Error('google_play_access_token_missing')

    const response = await fetch(
      `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(packageName)}/purchases/subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`,
      { headers: { Authorization: `Bearer ${accessToken}` } },
    )
    if (!response.ok) {
      return json({ error: 'Satın alma Google Play tarafından doğrulanamadı.' }, 400)
    }

    const purchase = await response.json() as {
      subscriptionState?: string
      lineItems?: Array<{ expiryTime?: string; productId?: string }>
      startTime?: string
    }
    const lineItem = purchase.lineItems?.find((item) => item.productId === productId)
    const expiresAt = lineItem?.expiryTime ? new Date(lineItem.expiryTime) : null
    const state = purchase.subscriptionState ?? ''
    const activeStates = new Set([
      'SUBSCRIPTION_STATE_ACTIVE',
      'SUBSCRIPTION_STATE_IN_GRACE_PERIOD',
      'SUBSCRIPTION_STATE_CANCELED',
    ])
    if (!lineItem || !expiresAt || Number.isNaN(expiresAt.getTime()) || !activeStates.has(state)) {
      return json({ error: 'Aktif abonelik bulunamadı.' }, 400)
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const tokenHash = await sha256(purchaseToken)
    const billingPeriod = productId === yearlyId ? 'yearly' : 'monthly'
    const status = state === 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD' ? 'grace' : 'active'
    const startedAt = purchase.startTime ?? new Date().toISOString()
    const { error: upsertError } = await admin.from('plus_entitlements').upsert({
      user_id: userData.user.id,
      product_id: productId,
      billing_period: billingPeriod,
      status,
      store: 'google_play',
      purchase_token_hash: tokenHash,
      started_at: startedAt,
      expires_at: expiresAt.toISOString(),
      verified_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    })
    if (upsertError) throw upsertError

    const { error: credentialError } = await admin.from('plus_purchase_credentials').upsert({
      user_id: userData.user.id,
      store: 'google_play',
      product_id: productId,
      purchase_token: purchaseToken,
      last_verified_at: new Date().toISOString(),
      last_store_state: state,
      updated_at: new Date().toISOString(),
    })
    if (credentialError) throw credentialError

    return json({ active: true, billing_period: billingPeriod, expires_at: expiresAt.toISOString() }, 200)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'Doğrulama başarısız.' },
      500,
    )
  }
})

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value))
  return Array.from(new Uint8Array(digest))
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('')
}

function requiredEnv(name: string): string {
  const value = Deno.env.get(name)
  if (!value) throw new Error(`${name}_missing`)
  return value
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
}
