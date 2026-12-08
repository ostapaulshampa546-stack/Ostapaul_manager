"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requestContext } from "@/lib/auth/context";
import { realDeps } from "@/lib/auth/deps";
import { login } from "@/lib/auth/flows";
import { friendlyDbError } from "@/lib/school/errors";
import { sessionClient } from "@/lib/supabase/server";

export type YearEndState = { error?: string | null; ok?: string | null };
const UUID = /^[0-9a-f-]{36}$/;
const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();

/** Passe / redouble / quitte (secrétariat et direction) */
export async function setDecisionAction(school: string, klass: string, student: string, decision: string): Promise<YearEndState> {
  if (![school, klass, student].every((x) => UUID.test(x)) || !["passe", "redouble", "quitte"].includes(decision)) {
    return { error: "Ligne inconnue : rechargez la page." };
  }
  const { error } = await (await sessionClient()).rpc("set_year_end_decision", { p_class: klass, p_student: student, p_decision: decision });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${school}/fin-annee`);
  return { ok: "Enregistré." };
}

/**
 * Clôture de l'année (propriétaire). Le propriétaire retape son mot de passe et son code :
 * la session est renouvelée ici, et la base vérifie qu'ils datent de moins de 10 minutes.
 */
export async function closeYearAction(_: YearEndState, f: FormData): Promise<YearEndState> {
  const school = text(f, "school"), keep = text(f, "keepTeachers"), code = text(f, "code").replace(/\s/g, "");
  if (!UUID.test(school)) return { error: "École inconnue." };
  if (!["oui", "non"].includes(keep)) return { error: "Indiquez si les enseignants gardent leur classe." };
  if (text(f, "confirm") !== "oui") return { error: "Cochez la case pour confirmer : la clôture est définitive." };
  if (!/^\d{6}$/.test(code)) return { error: "Le code de double authentification a 6 chiffres." };

  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return { error: "Connectez-vous d'abord." };
  const { data: me } = await supabase.from("profiles").select("phone").eq("user_id", user.id).maybeSingle();
  if (!me?.phone) return { error: "Compte introuvable." };

  // 1. Mot de passe (mêmes limites d'essais que la connexion)
  const deps = { ...realDeps(), signIn: async (id: string, pw: string) =>
    !(await supabase.auth.signInWithPassword({ email: id, password: pw })).error };
  const r = await login(deps, await requestContext(), { phone: me.phone, password: String(f.get("password") ?? "") });
  if (!r.ok) return { error: r.error };
  // 2. Code de double authentification
  const { data: factors } = await supabase.auth.mfa.listFactors();
  const factor = factors?.totp.find((x) => x.status === "verified");
  if (!factor) return { error: "Activez d'abord la double authentification (Sécurité du compte)." };
  const { error: e2 } = await supabase.auth.mfa.challengeAndVerify({ factorId: factor.id, code });
  if (e2) return { error: "Code incorrect ou expiré. Retapez votre mot de passe et le code affiché maintenant." };
  // 3. La clôture
  const { error } = await supabase.rpc("close_school_year", { p_school: school, p_keep_teachers: keep === "oui" });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${school}`);
  redirect(`/ecole/${school}?annee=nouvelle`);
}

/** Placer un élève de 1re humanités dans une classe de son option */
export async function placeStudentAction(_: YearEndState, f: FormData): Promise<YearEndState> {
  const school = text(f, "school"), pending = text(f, "pending"), klass = text(f, "class");
  if (!UUID.test(school) || !UUID.test(pending)) return { error: "Ligne inconnue : rechargez la page." };
  if (!UUID.test(klass)) return { error: "Choisissez la classe." };
  const { data, error } = await (await sessionClient()).rpc("place_pending_student", { p_pending: pending, p_class: klass });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${school}/a-placer`);
  return { ok: `Placé : matricule ${data}.` };
}
