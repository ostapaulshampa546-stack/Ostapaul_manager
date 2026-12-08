"use server";
import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { friendlyDbError } from "@/lib/school/errors";
import { sessionClient } from "@/lib/supabase/server";

export type SchoolFormState = { error?: string | null; ok?: string | null };
const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();
const TIMEZONES = ["Africa/Kinshasa", "Africa/Lubumbashi"];
const UUID = /^[0-9a-f-]{36}$/;

async function call(fn: string, args: Record<string, unknown>) {
  const { data, error } = await (await sessionClient()).rpc(fn, args);
  return { data, error: error ? friendlyDbError(error.message) : null };
}

export async function createSchoolAction(_: SchoolFormState, f: FormData): Promise<SchoolFormState> {
  const name = text(f, "name");
  const startYear = Number(text(f, "startYear"));
  const tz = text(f, "timezone");
  if (name.length < 2) return { error: "Écrivez le nom de l'école." };
  if (!Number.isInteger(startYear) || startYear < 2024 || startYear > 2100) return { error: "Année scolaire invalide." };
  if (!TIMEZONES.includes(tz)) return { error: "Choisissez la ville de référence pour l'heure." };
  const { data, error } = await call("create_school", {
    p_name: name, p_start_year: startYear, p_timezone: tz,
    p_starts_on: text(f, "startsOn") || null, p_ends_on: text(f, "endsOn") || null,
  });
  if (error) return { error };
  redirect(`/ecole/${data as string}`);
}

export async function updateSettingsAction(_: SchoolFormState, f: FormData): Promise<SchoolFormState> {
  const school = text(f, "school");
  const late = text(f, "lateTime");
  const max = Number(text(f, "maxClassSize"));
  if (!UUID.test(school)) return { error: "École inconnue." };
  if (!/^\d{2}:\d{2}$/.test(late)) return { error: "Heure de début des cours invalide (ex. 07:30)." };
  if (!Number.isInteger(max) || max < 1 || max > 200) return { error: "L'effectif maximum doit être entre 1 et 200." };
  if (!TIMEZONES.includes(text(f, "timezone"))) return { error: "Fuseau invalide." };
  const mode = text(f, "scanMode");
  if (!["entree", "classe"].includes(mode)) return { error: "Choisissez où se fait le contrôle des présences." };
  const { error } = await call("update_school_settings", {
    p_school: school, p_name: text(f, "name"), p_late_time: late, p_max_class_size: max, p_timezone: text(f, "timezone"),
  });
  if (error) return { error };
  if (mode !== text(f, "scanModeBefore")) {
    const r = await call("set_scan_mode", { p_school: school, p_mode: mode });
    if (r.error) return { error: r.error };
  }
  revalidatePath(`/ecole/${school}`);
  return { ok: "Réglages enregistrés." };
}

export async function saveOptionAction(_: SchoolFormState, f: FormData): Promise<SchoolFormState> {
  const school = text(f, "school");
  const code = text(f, "code").toUpperCase();
  const name = text(f, "name");
  if (!UUID.test(school)) return { error: "École inconnue." };
  if (!/^[A-Z]{2,6}$/.test(code)) return { error: "Le code a 2 à 6 lettres, sans chiffre ni espace (ex. PED)." };
  if (name.length < 2) return { error: "Écrivez le nom de l'option." };
  const { error } = await call("save_option", { p_school: school, p_code: code, p_name: name, p_active: f.get("active") !== "non" });
  if (error) return { error };
  revalidatePath(`/ecole/${school}/options`);
  return { ok: `Option ${code} enregistrée.` };
}

export async function createClassesAction(_: SchoolFormState, f: FormData): Promise<SchoolFormState> {
  const school = text(f, "school");
  const cycle = text(f, "cycle");
  const level = Number(text(f, "level"));
  const option = text(f, "option") || null;
  const sections = [...f.getAll("section").map(String), ...text(f, "otherSections").split(/[\s,;]+/)]
    .map((s) => s.trim().toUpperCase()).filter(Boolean);
  if (!UUID.test(school)) return { error: "École inconnue." };
  if (!["P", "E", "H"].includes(cycle)) return { error: "Choisissez le cycle." };
  if (cycle === "H" && !option) return { error: "Choisissez l'option des humanités." };
  if (sections.length === 0) return { error: "Cochez au moins une section." };
  if (sections.some((s) => !/^[A-Z]{1,2}$/.test(s))) return { error: "Une section est une ou deux lettres (A, B, C…)." };
  const { data, error } = await call("create_classes", {
    p_school: school, p_cycle: cycle, p_level: level, p_sections: sections, p_option: cycle === "H" ? option : null,
  });
  if (error) return { error };
  revalidatePath(`/ecole/${school}`);
  const n = data as number;
  return { ok: n === 0 ? "Ces classes existaient déjà." : `${n} classe(s) créée(s).` };
}

export async function deleteClassAction(_: SchoolFormState, f: FormData): Promise<SchoolFormState> {
  const school = text(f, "school");
  const klass = text(f, "class");
  if (!UUID.test(school) || !UUID.test(klass)) return { error: "Classe inconnue." };
  const { error } = await call("delete_class", { p_class: klass });
  if (error) return { error };
  revalidatePath(`/ecole/${school}`);
  return { ok: "Classe supprimée." };
}
