import "server-only";
/**
 * Appel en classe (étape 5c) : classes que la personne peut appeler, et liste d'une classe.
 * Tout est lu avec les droits de la personne connectée (la base décide).
 */
import type { DayRow } from "../attendance/table";
import { todayIn } from "../attendance/table";
import { loadSchool } from "../school/data";
import type { Cycle } from "../school/labels";
import { sessionClient } from "../supabase/server";

export type CallClass = {
  class_id: string; cycle: Cycle; level: number; section: string; option_code: string | null;
  students: number; scanned: number; closed_at: string | null;
};
export type RollCall = {
  school: { id: string; name: string; timezone: string; lateTime: string };
  klass: CallClass; day: string; rows: DayRow[];
};

/** Les classes que je peux appeler aujourd'hui (vide si l'école contrôle à l'entrée) */
export async function loadCallClasses(schoolId: string): Promise<CallClass[]> {
  const { data, error } = await (await sessionClient()).rpc("roll_call_classes", { p_school: schoolId });
  return error ? [] : ((data ?? []) as CallClass[]);
}

/** Une classe pendant l'appel : élèves et statut du jour */
export async function loadRollCall(schoolId: string, classId: string): Promise<RollCall | null> {
  const v = await loadSchool(schoolId);
  if (!v || v.school.scan_mode !== "classe") return null;
  const klass = (await loadCallClasses(schoolId)).find((c) => c.class_id === classId);
  if (!klass) return null;
  const day = todayIn(v.school.timezone);
  const { data, error } = await (await sessionClient()).rpc("class_day_table", { p_class: classId, p_day: day });
  if (error) return null;
  return {
    school: { id: schoolId, name: v.school.name, timezone: v.school.timezone, lateTime: v.school.late_time.slice(0, 5) },
    klass, day, rows: (data ?? []) as DayRow[],
  };
}
