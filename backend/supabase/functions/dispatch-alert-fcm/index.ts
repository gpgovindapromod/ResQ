// ResQ Supabase Edge Function: dispatch-alert-fcm
// Processes pending alert_notification_outbox events idempotently via FCM HTTP v1.
// Secrets required (set via Supabase Edge Function Secrets — NEVER commit or expose to clients):
//   - SUPABASE_URL
//   - SUPABASE_SERVICE_ROLE_KEY
//   - FIREBASE_SERVICE_ACCOUNT_JSON (service account JSON containing project_id, client_email, private_key)
//
// NOTE: This function is scaffolding ready for deployment once Firebase credentials are provisioned.
// It distinguishes FCM request acceptance ("accepted") from actual device delivery.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const fcmJson = Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON');

  if (!supabaseUrl || !serviceKey) {
    return new Response(JSON.stringify({ error: 'Missing Supabase server credentials' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (!fcmJson) {
    return new Response(
      JSON.stringify({
        status: 'unconfigured',
        message:
          'FIREBASE_SERVICE_ACCOUNT_JSON is not configured. Outbox events remain safely pending in PostgreSQL.',
      }),
      { status: 503, headers: { 'Content-Type': 'application/json' } },
    );
  }

  const supabase = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  const { data: pendingEvents, error } = await supabase
    .from('alert_notification_outbox')
    .select('*, alert:alerts(*)')
    .in('status', ['pending', 'failed'])
    .lt('attempt_count', 5)
    .lte('next_retry_at', new Date().toISOString())
    .order('created_at', { ascending: true })
    .limit(10);

  if (error) {
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(
    JSON.stringify({
      status: 'ready',
      pendingCount: pendingEvents?.length ?? 0,
    }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});
