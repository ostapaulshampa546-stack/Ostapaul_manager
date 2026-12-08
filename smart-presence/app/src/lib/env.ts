import "server-only";

/** Variables du serveur. Une valeur manquante arrête l'action avec un message clair. */
function need(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Variable d'environnement manquante : ${name}`);
  return v;
}

export const serverEnv = {
  get supabaseUrl() { return need("NEXT_PUBLIC_SUPABASE_URL"); },
  get anonKey() { return need("NEXT_PUBLIC_SUPABASE_ANON_KEY"); },
  get serviceKey() { return need("SUPABASE_SERVICE_ROLE_KEY"); },
  get hmacSecret() { return need("SP_HMAC_SECRET"); },
  get turnstileSecret() { return need("TURNSTILE_SECRET_KEY"); },
};
