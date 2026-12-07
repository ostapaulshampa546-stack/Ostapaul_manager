/**
 * Tableau de présence d'une classe pour un jour (étape 6).
 * Colonnes validées : N°, Nom, Postnom, Prénom, Date, Heure, Statut, Motif.
 */
export type DayStatus = "present" | "retard" | "absent" | "pas_encore";
export type DayRow = {
  n: number; student_id: string; last_name: string; post_name: string | null; first_name: string | null;
  matricule: string; scanned_at: string | null; status: DayStatus; reason: string | null; source: string | null;
};

export const STATUS_LABEL: Record<DayStatus, string> = {
  present: "Présent", retard: "En retard", absent: "Absent", pas_encore: "Pas encore arrivé",
};
export const SOURCE_LABEL: Record<string, string> = { scan: "scan", hors_ligne: "scan sans internet", manuel: "corrigé à la main" };
export const COLUMNS = ["N°", "Nom", "Postnom", "Prénom", "Date", "Heure", "Statut", "Motif"] as const;
export const CORRECTION_DAYS = 7;

const DAY = /^\d{4}-\d{2}-\d{2}$/;

/** Aujourd'hui dans le fuseau de l'école (AAAA-MM-JJ) */
export function todayIn(timeZone: string, now = new Date()): string {
  return now.toLocaleDateString("fr-CA", { timeZone });
}

/** Jour demandé dans l'adresse, sinon aujourd'hui */
export function parseDay(value: string | undefined, timeZone: string): string {
  if (value && DAY.test(value) && !Number.isNaN(Date.parse(value + "T00:00:00Z"))) return value;
  return todayIn(timeZone);
}

export function shiftDay(day: string, delta: number): string {
  const d = new Date(day + "T12:00:00Z");
  d.setUTCDate(d.getUTCDate() + delta);
  return d.toISOString().slice(0, 10);
}

/** « lundi 7 décembre 2026 » */
export function longDate(day: string): string {
  return new Date(day + "T12:00:00Z").toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long", year: "numeric", timeZone: "UTC" });
}

/** « 07/12/2026 » (colonne Date) */
export function shortDate(day: string): string {
  return new Date(day + "T12:00:00Z").toLocaleDateString("fr-FR", { timeZone: "UTC" });
}

export function hourOf(iso: string | null, timeZone: string): string {
  return iso ? new Date(iso).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit", timeZone }) : "";
}

export function summary(rows: DayRow[]) {
  const c = { present: 0, retard: 0, absent: 0, pas_encore: 0 } as Record<DayStatus, number>;
  for (const r of rows) c[r.status]++;
  return { ...c, total: rows.length };
}

/** Qui peut corriger ce jour (la base revérifie) */
export function rightsFor(role: string | null, day: string, today: string) {
  const direction = role === "proprietaire" || role === "administrateur";
  const manage = direction || role === "secretariat";
  const inWindow = day <= today && (direction || day >= shiftDay(today, -CORRECTION_DAYS));
  return { correct: manage && inWindow, reason: (manage || role === "enseignant") && inWindow };
}

/** Une ligne du tableau exporté, dans l'ordre des colonnes */
export function exportRow(r: DayRow, day: string, timeZone: string): (string | number)[] {
  return [r.n, r.last_name, r.post_name ?? "", r.first_name ?? "", shortDate(day), hourOf(r.scanned_at, timeZone),
          STATUS_LABEL[r.status], r.reason ?? ""];
}

/** Heure à partir de laquelle un élève non scanné est absent : heure de retard + 2 h (« 09:30 ») */
export function absentFrom(lateTime: string): string {
  const [h, m] = lateTime.split(":").map(Number);
  const t = Math.min((h ?? 0) * 60 + (m ?? 0) + 120, 23 * 60 + 59);
  return `${String(Math.floor(t / 60)).padStart(2, "0")}:${String(t % 60).padStart(2, "0")}`;
}
