"use server";
import { revalidatePath } from "next/cache";
import { friendlyDbError } from "@/lib/school/errors";
import { sessionClient } from "@/lib/supabase/server";

export type AttendanceFormState = { error?: string | null; ok?: string | null };

const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();
const UUID = /^[0-9a-f-]{36}$/;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

function ids(f: FormData) {
  const school = text(f, "school"), klass = text(f, "class"), student = text(f, "student"), day = text(f, "day");
  return UUID.test(school) && UUID.test(klass) && UUID.test(student) && DAY.test(day) ? { school, klass, student, day } : null;
}

/** Secrétariat et direction : présent, retard, absent, ou « automatique » (retire la correction) */
export async function setAttendanceAction(_: AttendanceFormState, f: FormData): Promise<AttendanceFormState> {
  const t = ids(f); const status = text(f, "status"); const time = text(f, "time");
  if (!t) return { error: "Ligne inconnue : rechargez la page." };
  if (!["present", "retard", "absent", "automatique"].includes(status)) return { error: "Choisissez le statut." };
  if ((status === "present" || status === "retard") && !TIME.test(time)) return { error: "Indiquez l'heure d'arrivée (ex. 07:45)." };
  const reason = text(f, "reason");
  if (reason.length > 200) return { error: "Motif : 200 caractères au plus." };
  const { error } = await (await sessionClient()).rpc("set_attendance", {
    p_class: t.klass, p_student: t.student, p_day: t.day, p_status: status,
    p_time: status === "present" || status === "retard" ? time : null, p_reason: reason || null,
  });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${t.school}/classe/${t.klass}/presence`);
  return { ok: "Enregistré." };
}

/** Motif d'une absence ou d'un retard (aussi l'enseignant de la classe) */
export async function setReasonAction(_: AttendanceFormState, f: FormData): Promise<AttendanceFormState> {
  const t = ids(f); const reason = text(f, "reason");
  if (!t) return { error: "Ligne inconnue : rechargez la page." };
  if (reason.length > 200) return { error: "Motif : 200 caractères au plus." };
  const { error } = await (await sessionClient()).rpc("set_attendance_reason", {
    p_class: t.klass, p_student: t.student, p_day: t.day, p_reason: reason,
  });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${t.school}/classe/${t.klass}/presence`);
  return { ok: reason ? "Motif enregistré." : "Motif effacé." };
}
