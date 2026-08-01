import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders })
  }

  try {
    const authorization = req.headers.get('Authorization')
    if (!authorization) {
      return json({ error: 'Oturum gerekli.' }, 401)
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL')
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      return json({ error: 'Sunucu yapılandırması eksik.' }, 500)
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false },
    })
    const { data: userData, error: userError } = await userClient.auth.getUser()
    if (userError || !userData.user) {
      return json({ error: 'Geçersiz oturum.' }, 401)
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    })

    const userId = userData.user.id
    await removeFolder(adminClient, 'avatars', userId)
    await removeFolder(adminClient, 'verification-media', userId)

    const { error: deleteError } = await adminClient.auth.admin.deleteUser(
      userId,
      false,
    )
    if (deleteError) throw deleteError

    return json({ deleted: true }, 200)
  } catch (error) {
    return json(
      { error: error instanceof Error ? error.message : 'Hesap silinemedi.' },
      500,
    )
  }
})

function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  })
}

async function removeFolder(client: ReturnType<typeof createClient>, bucket: string, folder: string) {
  const paths: string[] = []
  const walk = async (prefix: string) => {
    const listed = await client.storage.from(bucket).list(prefix, { limit: 1000 })
    if (listed.error) throw listed.error
    for (const item of listed.data ?? []) {
      const path = `${prefix}/${item.name}`
      if (item.id) paths.push(path)
      else await walk(path)
    }
  }
  await walk(folder)
  for (let index = 0; index < paths.length; index += 100) {
    const removed = await client.storage.from(bucket).remove(paths.slice(index, index + 100))
    if (removed.error) throw removed.error
  }
}
