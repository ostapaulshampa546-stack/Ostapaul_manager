"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { serverEnv } from "@/lib/env";
import { friendlyDbError } from "@/lib/school/errors";
import { sessionClient } from "@/lib/supabase/server";
import { realFirstPasswordDeps, realTeamDeps } from "@/lib/team/deps";
import { addMember, chooseFirstPassword, MEMBER_ROLES, mustChangePassword, resetMemberMfa, resetMemberPassword } from "@/lib/team/flows";

export type TeamFormState = {
  error?: string | null; field?: string; ok?: string | null;
  /** Mot de passe provisoire : affiché une seule fois, jamais gardé */
  tempPassword?: string; person?: { fullName: string; phone: string };
  /** Numéro déjà inscrit : invitation envoyée, la personne doit accepter */
  invited?: { fullName: string; phone: string };
  codes?: string[]; next?: string;
  values?: { fullName?: string; phone?: string; role?: string };
};

const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();
const UUID = /^[0-9a-f-]{36}$/;
const SERVER = "Le service est momentanément indisponible. Réessayez dans quelques minutes.";

function ids(f: FormData): { school: string; user: string } | null {
  const school = text(f, "school"); const user = text(f, "user");
  return UUID.test(school) && UUID.test(user) ? { school, user } : null;
}

async function call(fn: string, args: Record<string, unknown>) {
  const { error } = await (await sessionClient()).rpc(fn, args);
  return error ? friendlyDbError(error.message) : null;
}

function refresh(school: string, user?: string) {
  revalidatePath(`/ecole/${school}/equipe`);
  if (user) revalidatePath(`/ecole/${school}/equipe/${user}`);
}

// ---------------------------------------------------------------------------
export async function addMemberAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const school = text(f, "school");
  const values = { fullName: text(f, "fullName"), phone: text(f, "phone"), role: text(f, "role") };
  if (!UUID.test(school)) return { error: "École inconnue." };
  try {
    const r = await addMember(realTeamDeps(), serverEnv.hmacSecret, { school, ...values });
    if (!r.ok) return { error: r.error, field: r.field, values };
    refresh(school);
    if ("invited" in r) return { invited: { fullName: r.fullName, phone: r.phone } };
    return { tempPassword: r.password, person: { fullName: r.fullName, phone: r.phone } };
  } catch (e) {
    console.error("[ajout-membre]", e instanceof Error ? e.message : "erreur");
    return { error: SERVER, values };
  }
}

export async function changeRoleAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const t = ids(f); const role = text(f, "role");
  if (!t) return { error: "Membre inconnu." };
  if (!(MEMBER_ROLES as readonly string[]).includes(role)) return { error: "Choisissez le rôle." };
  const error = await call("change_member_role", { p_school: t.school, p_user: t.user, p_role: role });
  if (error) return { error };
  refresh(t.school, t.user);
  return { ok: "Rôle modifié." };
}

export async function setActiveAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const t = ids(f); const active = text(f, "active") === "oui";
  if (!t) return { error: "Membre inconnu." };
  const error = await call("set_member_active", { p_school: t.school, p_user: t.user, p_active: active });
  if (error) return { error };
  refresh(t.school, t.user);
  return { ok: active ? "Accès rétabli." : "Accès retiré : cette personne ne voit plus rien de l'école." };
}

export async function teacherClassesAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const t = ids(f);
  const classes = f.getAll("class").map(String).filter((c) => UUID.test(c));
  if (!t) return { error: "Membre inconnu." };
  const error = await call("set_teacher_classes", { p_school: t.school, p_user: t.user, p_classes: classes });
  if (error) return { error };
  refresh(t.school, t.user);
  return { ok: classes.length ? `${classes.length} classe(s) attribuée(s).` : "Aucune classe attribuée." };
}

export async function resetPasswordAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const t = ids(f);
  if (!t) return { error: "Membre inconnu." };
  try {
    const r = await resetMemberPassword(realTeamDeps(), t.school, t.user);
    if (!r.ok) return { error: r.error };
    refresh(t.school, t.user);
    return { tempPassword: r.password };
  } catch { return { error: SERVER }; }
}

export async function resetMfaAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const t = ids(f);
  if (!t) return { error: "Membre inconnu." };
  try {
    const r = await resetMemberMfa(realTeamDeps(), t.school, t.user);
    if (!r.ok) return { error: r.error };
    refresh(t.school, t.user);
    return { ok: "Double authentification retirée. La personne devra l'activer de nouveau à sa prochaine connexion." };
  } catch { return { error: SERVER }; }
}

// ---------------------------------------------------------------------------
/** Première connexion : la personne remplace le mot de passe provisoire par le sien. */
export async function firstPasswordAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect("/connexion");
  if (!mustChangePassword(user.app_metadata)) redirect("/accueil");
  try {
    const { data: profile } = await supabase.from("profiles").select("phone, full_name").eq("user_id", user.id).maybeSingle();
    if (!profile) return { error: SERVER };
    const r = await chooseFirstPassword(realFirstPasswordDeps(), serverEnv.hmacSecret, {
      userId: user.id, phone: profile.phone, fullName: profile.full_name,
      password: String(f.get("password") ?? ""), confirm: String(f.get("confirm") ?? ""),
    });
    if (!r.ok) return { error: r.error, field: r.field };
    await supabase.auth.refreshSession();     // nouveau jeton, sans le drapeau « provisoire »
    const { data: roles } = await supabase.from("school_members").select("role").eq("user_id", user.id);
    const manager = (roles ?? []).some((m) => m.role === "proprietaire" || m.role === "administrateur");
    const { data: aal } = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    const next = manager && aal?.currentLevel !== "aal2" && aal?.nextLevel !== "aal2"
      ? "/securite/double-authentification" : "/accueil";
    return { codes: r.codes, next };
  } catch (e) {
    console.error("[premier-mot-de-passe]", e instanceof Error ? e.message : "erreur");
    return { error: SERVER };
  }
}

// ---------------------------------------------------------------------------
// Invitation dans une 2e école (étape 4e)
export async function cancelInviteAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const school = text(f, "school"); const invite = text(f, "invite");
  if (!UUID.test(school) || !UUID.test(invite)) return { error: "Invitation inconnue." };
  const error = await call("cancel_school_invite", { p_invite: invite });
  if (error) return { error };
  refresh(school);
  return { ok: "Invitation annulée." };
}

export async function answerInviteAction(_: TeamFormState, f: FormData): Promise<TeamFormState> {
  const invite = text(f, "invite"); const accept = text(f, "answer") === "oui";
  if (!UUID.test(invite)) return { error: "Invitation inconnue." };
  const { data, error } = await (await sessionClient()).rpc("answer_school_invite", { p_invite: invite, p_accept: accept });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath("/accueil");
  if (accept && typeof data === "string" && UUID.test(data)) redirect(`/ecole/${data}`);
  return { ok: accept ? "Invitation acceptée." : "Invitation refusée." };
}
