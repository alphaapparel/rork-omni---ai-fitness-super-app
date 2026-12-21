// Deletes the signed-in user's Omni data, then retires their Rork account.
// The caller's own token proves who they are: the database accepts it or refuses it.
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const RORK_AUTH_URL = Deno.env.get("RORK_AUTH_URL") ?? "";
const RORK_AUTH_SECRET_KEY = Deno.env.get("RORK_AUTH_SECRET_KEY") ?? "";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

function subject(token: string): string | null {
  try {
    const part = token.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    const payload = JSON.parse(atob(part.padEnd(Math.ceil(part.length / 4) * 4, "=")));
    return typeof payload.sub === "string" ? payload.sub : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.replace(/^Bearer\s+/i, "");
  const userId = token ? subject(token) : null;
  if (!userId) return json({ error: "unauthorized" }, 401);

  // 1. Delete the user's rows as the user. A token the database refuses stops here.
  const rpc = await fetch(`${SUPABASE_URL}/rest/v1/rpc/delete_my_data`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, apikey: ANON_KEY, "Content-Type": "application/json" },
    body: "{}",
  });
  if (!rpc.ok) return json({ error: "data_delete_failed" }, rpc.status === 401 || rpc.status === 403 ? 401 : 502);

  // 2. Retire the account on Rork. Safe to repeat: an unknown id answers deleted: false.
  if (!RORK_AUTH_URL || !RORK_AUTH_SECRET_KEY) return json({ error: "account_delete_unavailable" }, 502);
  const res = await fetch(`${RORK_AUTH_URL}/oauth/users/delete`, {
    method: "POST",
    headers: { Authorization: `Bearer ${RORK_AUTH_SECRET_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ user_id: userId }),
  });
  if (!res.ok) return json({ error: "account_delete_failed" }, 502);
  return json({ deleted: true });
});
