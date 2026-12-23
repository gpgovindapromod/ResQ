import type { SupabaseClient } from '@supabase/supabase-js';

export const API_BASE_URL = (
  (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim() ?? ''
).replace(/\/+$/, '');

export const isFastApiConfigured = API_BASE_URL.length > 0;

export async function fastApiRequest<T>(
  supabase: SupabaseClient,
  method: string,
  path: string,
  body?: unknown,
): Promise<T> {
  const { data } = await supabase.auth.getSession();
  const token = data.session?.access_token;
  if (!token) {
    throw new Error('Authentication required');
  }

  const resp = await fetch(`${API_BASE_URL}${path}`, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });

  if (!resp.ok) {
    let message = `API request failed (${resp.status})`;
    try {
      const errBody = (await resp.json()) as { detail?: unknown };
      if (typeof errBody.detail === 'string') {
        message = errBody.detail;
      } else if (errBody.detail) {
        message = JSON.stringify(errBody.detail);
      }
    } catch {
      // keep default message
    }
    throw new Error(message);
  }

  return (await resp.json()) as T;
}
