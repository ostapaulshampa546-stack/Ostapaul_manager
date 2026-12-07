"use server";
import { revalidatePath } from "next/cache";
import { qrPath, type QrPath } from "@/lib/cards/qr";
import { friendlyDbError } from "@/lib/school/errors";
import { classLabel, type Cycle } from "@/lib/school/labels";
import { sessionClient } from "@/lib/supabase/server";

export type PrintedCard = {
  studentId: string; lastName: string; postName: string | null; firstName: string | null;
  matricule: string; hasPhoto: boolean; qr: QrPath;
};
export type CardSheet = { school: string; year: string; classLabel: string; cards: PrintedCard[] };
export type CardFormState = { error?: string | null; ok?: string | null; sheet?: CardSheet };

const text = (f: FormData, k: string) => String(f.get(k) ?? "").trim();
const UUID = /^[0-9a-f-]{36}$/;
const REASONS = ["emission", "perdue", "abimee", "volee", "reimpression"];

/**
 * Prépare des cartes à imprimer. Les jetons sont créés par la base et ne passent qu'ici,
 * transformés aussitôt en dessin de QR : ils ne sont gardés nulle part.
 */
export async function printCardsAction(_: CardFormState, f: FormData): Promise<CardFormState> {
  const school = text(f, "school"); const klass = text(f, "class"); const student = text(f, "student");
  const reason = text(f, "reason") || "emission";
  const all = text(f, "which") === "toutes";
  if (!UUID.test(school) || !UUID.test(klass)) return { error: "Classe inconnue." };
  if (!REASONS.includes(reason)) return { error: "Motif inconnu." };
  if (student && !UUID.test(student)) return { error: "Élève inconnu." };

  const supabase = await sessionClient();
  const { data, error } = await supabase.rpc("issue_cards", {
    p_class: klass, p_students: student ? [student] : null,
    p_only_missing: !student && !all, p_reason: student ? reason : all ? "reimpression" : "emission",
  });
  if (error) return { error: friendlyDbError(error.message) };
  const issued = (data ?? []) as { student_id: string; token: string }[];
  if (issued.length === 0) return { ok: "Tous les élèves de cette classe ont déjà une carte valide." };

  const [schoolRow, classRow, students] = await Promise.all([
    supabase.from("schools").select("name").eq("id", school).single(),
    supabase.from("class_overview").select("cycle, level, section, option_code, year_id").eq("id", klass).single(),
    supabase.from("student_overview").select("student_id, last_name, post_name, first_name, matricule, has_photo, rank")
      .in("student_id", issued.map((c) => c.student_id)).order("rank"),
  ]);
  const year = classRow.data
    ? (await supabase.from("school_years").select("label").eq("id", classRow.data.year_id).single()).data?.label ?? "" : "";
  const tokens = new Map(issued.map((c) => [c.student_id, c.token]));
  revalidatePath(`/ecole/${school}`, "layout");
  return {
    sheet: {
      school: schoolRow.data?.name ?? "", year,
      classLabel: classRow.data ? classLabel({ ...classRow.data, cycle: classRow.data.cycle as Cycle }) : "",
      cards: (students.data ?? []).map((s) => ({
        studentId: s.student_id, lastName: s.last_name, postName: s.post_name, firstName: s.first_name,
        matricule: s.matricule, hasPhoto: s.has_photo, qr: qrPath(tokens.get(s.student_id)!),
      })),
    },
  };
}

export async function revokeCardAction(_: CardFormState, f: FormData): Promise<CardFormState> {
  const school = text(f, "school"); const student = text(f, "student"); const reason = text(f, "reason");
  if (!UUID.test(school) || !UUID.test(student)) return { error: "Élève inconnu." };
  const { error } = await (await sessionClient()).rpc("revoke_student_card", { p_student: student, p_reason: reason });
  if (error) return { error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${school}`, "layout");
  return { ok: "Carte annulée : elle sera refusée au scan (« Carte révoquée »)." };
}
