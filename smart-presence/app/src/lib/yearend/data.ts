import "server-only";
import { loadSchool } from "../school/data";
import { sessionClient } from "../supabase/server";
import type { Overview, YearEndRow } from "./plan";

/** Vue d'ensemble (direction et secrétariat ; la base revérifie) */
export async function loadYearEnd(schoolId: string) {
  const v = await loadSchool(schoolId);
  if (!v || !v.canManageStudents) return null;
  const { data, error } = await (await sessionClient()).rpc("year_end_overview", { p_school: schoolId });
  if (error || !data) return null;
  return { v, overview: data as Overview };
}

/** Une classe : chaque élève et sa classe l'an prochain */
export async function loadYearEndClass(schoolId: string, classId: string) {
  const v = await loadSchool(schoolId);
  const klass = v?.classes.find((c) => c.id === classId);
  if (!v || !klass || !v.canManageStudents) return null;
  const { data, error } = await (await sessionClient()).rpc("year_end_class", { p_class: classId });
  if (error) return null;
  return { v, klass, rows: (data ?? []) as YearEndRow[] };
}

export type Pending = { pending_id: string; student_id: string; last_name: string; post_name: string | null;
                        first_name: string | null; from_class: string };

/** Élèves de 1re humanités à placer dans une option (après la clôture) */
export async function loadPending(schoolId: string): Promise<Pending[]> {
  const { data, error } = await (await sessionClient()).rpc("list_pending_placements", { p_school: schoolId });
  return error ? [] : ((data ?? []) as Pending[]);
}
