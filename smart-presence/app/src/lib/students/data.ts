import "server-only";
import { sessionClient } from "../supabase/server";

export type StudentRow = {
  student_id: string; enrollment_id: string; class_id: string; last_name: string; post_name: string | null;
  first_name: string | null; rank: number; matricule: string; status: string; has_photo: boolean;
  photo_consent_at: string | null; photo_consent_by: string | null; card_issued_at: string | null;
};

const COLS = "student_id, enrollment_id, class_id, last_name, post_name, first_name, rank, matricule, status, has_photo, photo_consent_at, photo_consent_by, card_issued_at";

/** Élèves d'une classe (année active), lus avec les droits de la personne connectée. */
export async function loadClassStudents(classId: string): Promise<StudentRow[]> {
  const { data } = await (await sessionClient()).from("student_overview").select(COLS)
    .eq("class_id", classId).order("rank");
  return (data ?? []) as StudentRow[];
}

export async function loadStudent(studentId: string): Promise<StudentRow | null> {
  if (!/^[0-9a-f-]{36}$/.test(studentId)) return null;
  const { data } = await (await sessionClient()).from("student_overview").select(COLS)
    .eq("student_id", studentId).maybeSingle();
  return (data as StudentRow | null) ?? null;
}

export function fullName(s: { last_name: string; post_name: string | null; first_name: string | null }): string {
  return [s.last_name, s.post_name, s.first_name].filter(Boolean).join(" ");
}
