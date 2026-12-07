import "server-only";
import { loadSchool, type SchoolView } from "../school/data";
import { sessionClient } from "../supabase/server";
import { parseDay, todayIn, type DayRow } from "./table";

export type ClassDay = {
  v: SchoolView; klass: SchoolView["classes"][number]; day: string; today: string; rows: DayRow[];
};

/** Tableau d'une classe pour un jour, lu avec les droits de la personne connectée */
export async function loadClassDay(schoolId: string, classId: string, dayParam?: string): Promise<ClassDay | null> {
  const v = await loadSchool(schoolId);
  const klass = v?.classes.find((c) => c.id === classId);
  if (!v || !klass) return null;
  const day = parseDay(dayParam, v.school.timezone);
  const { data, error } = await (await sessionClient()).rpc("class_day_table", { p_class: classId, p_day: day });
  if (error) return null;
  return { v, klass, day, today: todayIn(v.school.timezone), rows: (data ?? []) as DayRow[] };
}

/** Toutes les classes de l'école pour un jour (export de la direction) */
export async function loadSchoolDay(schoolId: string, dayParam?: string) {
  const v = await loadSchool(schoolId);
  if (!v) return null;
  const day = parseDay(dayParam, v.school.timezone);
  const supabase = await sessionClient();
  const tables = [];
  for (const klass of v.classes) {
    const { data, error } = await supabase.rpc("class_day_table", { p_class: klass.id, p_day: day });
    if (!error) tables.push({ klass, rows: (data ?? []) as DayRow[] });
  }
  return { v, day, tables };
}
