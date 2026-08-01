import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-ortam-moderator-secret',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders })
  try {
    const expected = Deno.env.get('ORTAM_MODERATOR_SECRET')
    const supplied = req.headers.get('x-ortam-moderator-secret')
    if (!expected || !supplied || supplied !== expected) return json({ error: 'Yetkisiz.' }, 401)
    const url = Deno.env.get('SUPABASE_URL')
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!url || !serviceKey) return json({ error: 'Sunucu yapılandırması eksik.' }, 500)
    const body = await req.json()
    const contentType = String(body.content_type ?? '')
    const id = String(body.id ?? '')
    const decision = String(body.decision ?? '')
    const notes = String(body.notes ?? '').trim().slice(0, 1000)
    if (!id || !['approved', 'rejected'].includes(decision)) return json({ error: 'Geçersiz karar.' }, 400)
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } })

    if (contentType === 'photo') {
      const updated = await admin.from('profile_photos').update({
        moderation_status: decision,
        rejection_reason: decision === 'rejected' ? (notes || 'İçerik kurallarına uygun değil.') : null,
        updated_at: new Date().toISOString(),
      }).eq('id', id).select('user_id,storage_path,display_order').single()
      if (updated.error) throw updated.error
      if (decision === 'approved') {
        const first = await admin.from('profile_photos').select('storage_path')
          .eq('user_id', updated.data.user_id).eq('moderation_status', 'approved')
          .order('display_order').limit(1).maybeSingle()
        if (first.error) throw first.error
        if (first.data) {
          const avatarUrl = `${url}/storage/v1/object/public/avatars/${encodePath(first.data.storage_path)}?v=${Date.now()}`
          const profile = await admin.from('profiles').update({ avatar_path: first.data.storage_path, avatar_url: avatarUrl, updated_at: new Date().toISOString() }).eq('id', updated.data.user_id)
          if (profile.error) throw profile.error
        }
      }
      return json({ moderated: true }, 200)
    }

    if (contentType === 'verification') {
      const updated = await admin.from('verification_requests').update({
        status: decision, reviewer_notes: notes || null, reviewed_at: new Date().toISOString(),
      }).eq('id', id).eq('status', 'pending').select('user_id,request_type').single()
      if (updated.error) throw updated.error
      if (decision === 'approved') {
        const profile = await admin.from('profiles').update({ verification_status: 'verified', updated_at: new Date().toISOString() }).eq('id', updated.data.user_id)
        if (profile.error) throw profile.error
        if (updated.data.request_type === 'university') {
          const owner = await admin.from('profiles').select('university_id').eq('id', updated.data.user_id).single()
          if (owner.error) throw owner.error
          if (owner.data.university_id) {
            const membership = await admin.from('university_memberships').upsert({
              user_id: updated.data.user_id, university_id: owner.data.university_id,
              verification_status: 'verified', verified_at: new Date().toISOString(),
            }, { onConflict: 'university_id,user_id' })
            if (membership.error) throw membership.error
          }
        }
      }
      return json({ moderated: true }, 200)
    }
    return json({ error: 'Bilinmeyen içerik türü.' }, 400)
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : 'Moderasyon uygulanamadı.' }, 500)
  }
})

function encodePath(path: string) { return path.split('/').map(encodeURIComponent).join('/') }
function json(body: unknown, status: number) {
  return new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, 'Content-Type': 'application/json; charset=utf-8' } })
}
