import "server-only";
import { sessionClient } from "../supabase/server";
import { compareClasses, type Cycle } from "./labels";

export type SchoolView = {
  school: { id: string; name: string; late_time: string; max_class_size: number; timezone: string; scan_mode: "entree" | "classe" };
  year: { id: string; label: string; starts_on: string; ends_on: string; matricules_frozen_at: string | null } | null;
  role: string | null;
  canManage: boolean;
  /** Inscrire et gérer les élèves : propriétaire, administrateurs, secrétariat */
  canManageStudents: boolean;
  classes: { id: string; cycle: Cycle; level: number; section: string; option_code: string | null;
             option_name: string | null; capacity: number; students: number }[];
  options: { id: string; code: string; name: string; active: boolean }[];
};

/** Lit l'école avec les droits de la personne connectée (règles d'accès de la base). */
export async function loadSchool(id: string): Promise<SchoolView | null> {
  if (!/^[0-9a-f-]{36}$/.test(id)) return null;
  const supabase = await sessionClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return null;
  const [school, year, member, classes, options] = await Promise.all([
    supabase.from("schools").select("id, name, late_time, max_class_size, timezone, scan_mode").eq("id", id).maybeSingle(),
    supabase.from("school_years").select("id, label, starts_on, ends_on, matricules_frozen_at")
      .eq("school_id", id).eq("status", "active").maybeSingle(),
    supabase.from("school_members").select("role").eq("school_id", id).eq("user_id", user.id).maybeSingle(),
    supabase.from("class_overview").select("id, cycle, level, section, option_code, option_name, capacity, students, year_id")
      .eq("school_id", id),
    supabase.from("humanities_options").select("id, code, name, active").eq("school_id", id).order("code"),
  ]);
  if (!school.data) return null;
  const role = member.data?.role ?? null;
  return {
    school: school.data,
    year: year.data,
    role,
    canManage: role === "proprietaire" || role === "administrateur",
    canManageStudents: role === "proprietaire" || role === "administrateur" || role === "secretariat",
    classes: (classes.data ?? []).filter((c) => c.year_id === year.data?.id).sort(compareClasses) as SchoolView["classes"],
    options: options.data ?? [],
  };
}
