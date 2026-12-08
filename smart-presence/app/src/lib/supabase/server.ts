import "server-only";
import { createServerClient, type CookieOptions } from "@supabase/ssr";

type CookieList = { name: string; value: string; options: CookieOptions }[];
import { createClient } from "@supabase/supabase-js";
import { cookies } from "next/headers";
import { serverEnv } from "../env";

/** Client lié à la session de la personne (cookies). Lecture seulement, selon ses droits. */
export async function sessionClient() {
  const store = await cookies();
  return createServerClient(serverEnv.supabaseUrl, serverEnv.anonKey, {
    cookies: {
      getAll: () => store.getAll(),
      setAll: (list: CookieList) => {
        try { for (const c of list) store.set(c.name, c.value, c.options); } catch { /* page sans écriture */ }
      },
    },
  });
}

/** Client serveur (clé secrète). Ne doit JAMAIS être importé dans un composant du navigateur. */
export function adminClient() {
  return createClient(serverEnv.supabaseUrl, serverEnv.serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}
