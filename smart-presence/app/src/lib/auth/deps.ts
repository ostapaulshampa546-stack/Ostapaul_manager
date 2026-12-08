import "server-only";
import { serverEnv } from "../env";
import { adminClient, sessionClient } from "../supabase/server";
import type { AuthDeps } from "./flows";

async function rpc<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await adminClient().rpc(fn, args);
  if (error) throw new Error(`${fn} : ${error.message}`);
  return data as T;
}

/** Vérification anti-robot Cloudflare Turnstile, côté serveur. */
async function verifyHuman(token: string, ip: string | null): Promise<boolean> {
  if (!token) return false;
  const body = new URLSearchParams({ secret: serverEnv.turnstileSecret, response: token });
  if (ip) body.set("remoteip", ip);
  try {
    const res = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", { method: "POST", body });
    const json = (await res.json()) as { success?: boolean };
    return json.success === true;
  } catch {
    return false;
  }
}

export function realDeps(): AuthDeps {
  return {
    verifyHuman,
    rateCheck: async (kind, phone, device, ip) => {
      const r = await rpc<{ allowed: boolean; retry_after_seconds: number }>("sp_srv_rate_check",
        { p_kind: kind, p_phone: phone, p_device: device, p_ip: ip });
      return { allowed: r.allowed, retryAfterSeconds: r.retry_after_seconds };
    },
    recordAttempt: async (kind, phone, device, ip, success) => {
      await rpc("sp_srv_record_attempt", { p_kind: kind, p_phone: phone, p_device: device, p_ip: ip, p_success: success });
    },
    phoneAvailable: (phone) => rpc<boolean>("sp_srv_phone_available", { p_phone: phone }),
    createAuthUser: async (loginId, password) => {
      const { data, error } = await adminClient().auth.admin.createUser({ email: loginId, password, email_confirm: true });
      if (error || !data.user) throw new Error(error?.message ?? "création impossible");
      return data.user.id;
    },
    deleteAuthUser: async (userId) => { await adminClient().auth.admin.deleteUser(userId); },
    createProfile: async (userId, phone, fullName, hashes) => {
      await rpc("sp_srv_create_profile", { p_user: userId, p_phone: phone, p_full_name: fullName, p_code_hashes: hashes });
    },
    signIn: async (loginId, password) => {
      const { error } = await (await sessionClient()).auth.signInWithPassword({ email: loginId, password });
      return !error;
    },
    consumeRecoveryCode: (phone, hash) =>
      rpc<string | null>("sp_srv_consume_recovery_code", { p_phone: phone, p_code_hash: hash }),
    setPassword: async (userId, password) => {
      // Mot de passe choisi par la personne : le drapeau « provisoire » est effacé
      const { error } = await adminClient().auth.admin.updateUserById(userId, {
        password, app_metadata: { must_change_password: false, temp_password_until: null },
      });
      if (error) throw new Error(error.message);
    },
    revokeSessions: async (userId) => { await rpc("sp_srv_revoke_sessions", { p_user: userId }); },
    recordRecoveryReset: async (userId) => { await rpc("sp_srv_record_recovery_reset", { p_user: userId }); },
    replaceRecoveryCodes: async (userId, hashes) => {
      await rpc("sp_srv_replace_recovery_codes", { p_user: userId, p_code_hashes: hashes });
    },
  };
}
