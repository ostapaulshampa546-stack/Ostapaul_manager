"use server";
import { redirect } from "next/navigation";
import { requestContext } from "@/lib/auth/context";
import { realDeps } from "@/lib/auth/deps";
import { login, MESSAGES, recoverWithCode, regenerateCodes, signup } from "@/lib/auth/flows";
import { sessionClient } from "@/lib/supabase/server";
import { mustChangePassword, tempPasswordExpired } from "@/lib/team/flows";

const MESSAGES_TEAM = {
  tempExpired: "Ce mot de passe provisoire a expiré (72 heures). Demandez-en un nouveau à l'administrateur de votre école.",
};

export type FormState = {
  error?: string | null; field?: string; codes?: string[];
  /** Valeurs gardées après un refus (jamais les mots de passe) */
  values?: { fullName?: string; phone?: string; code?: string };
};

const text = (f: FormData, k: string) => String(f.get(k) ?? "");

/** Erreur imprévue : message simple à l'écran, détail (sans secret) dans les journaux du serveur. */
function unexpected(where: string, e: unknown): FormState {
  console.error(`[${where}]`, e instanceof Error ? e.message : "erreur");
  return { error: MESSAGES.server };
}

export async function signupAction(_: FormState, f: FormData): Promise<FormState> {
  try {
    const r = await signup(realDeps(), await requestContext(), {
      fullName: text(f, "fullName"), phone: text(f, "phone"), password: text(f, "password"),
      confirm: text(f, "confirm"), robotToken: text(f, "cf-turnstile-response"),
    });
    return r.ok ? { codes: r.codes }
      : { error: r.error, field: r.field, values: { fullName: text(f, "fullName"), phone: text(f, "phone") } };
  } catch (e) { return { ...unexpected("inscription", e), values: { fullName: text(f, "fullName"), phone: text(f, "phone") } }; }
}

export async function loginAction(_: FormState, f: FormData): Promise<FormState> {
  let next = "/accueil";
  try {
    const r = await login(realDeps(), await requestContext(), { phone: text(f, "phone"), password: text(f, "password") });
    if (!r.ok) return { error: r.error, field: r.field, values: { phone: text(f, "phone") } };
    const supabase = await sessionClient();
    const { data: { user } } = await supabase.auth.getUser();
    // Mot de passe provisoire donné par un administrateur : valable 72 heures, à changer tout de suite
    if (tempPasswordExpired(user?.app_metadata)) {
      await supabase.auth.signOut();
      return { error: MESSAGES_TEAM.tempExpired, values: { phone: text(f, "phone") } };
    }
    const { data } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    if (data?.nextLevel === "aal2" && data.currentLevel !== "aal2") next = "/connexion/code";
    else if (mustChangePassword(user?.app_metadata)) next = "/premiere-connexion";
  } catch (e) { return unexpected("connexion", e); }
  redirect(next);
}

export async function recoverAction(_: FormState, f: FormData): Promise<FormState> {
  try {
    const r = await recoverWithCode(realDeps(), await requestContext(), {
      phone: text(f, "phone"), code: text(f, "code"), password: text(f, "password"), confirm: text(f, "confirm"),
    });
    return r.ok ? { codes: r.codes }
      : { error: r.error, field: r.field, values: { phone: text(f, "phone"), code: text(f, "code") } };
  } catch (e) { return { ...unexpected("code-secours", e), values: { phone: text(f, "phone"), code: text(f, "code") } }; }
}

export async function regenerateCodesAction(_: FormState): Promise<FormState> {
  try {
    const supabase = await sessionClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return { error: "Session expirée. Reconnectez-vous." };
    const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    if (aal?.nextLevel === "aal2" && aal.currentLevel !== "aal2") {
      return { error: "Tapez d'abord le code de votre application d'authentification." };
    }
    const r = await regenerateCodes(realDeps(), await requestContext(), user.id);
    return r.ok ? { codes: r.codes } : { error: r.error };
  } catch (e) { return unexpected("nouveaux-codes", e); }
}

export async function signOutAction(): Promise<void> {
  try { await (await sessionClient()).auth.signOut(); } catch { /* déjà déconnecté */ }
  redirect("/connexion");
}
