/**
 * Fin d'année (étape 7) — partie pure, testée.
 * Chaque élève : passe (par défaut), redouble ou quitte l'école.
 */
export type Decision = "passe" | "redouble" | "quitte";
export const DECISIONS: { value: Decision; label: string }[] = [
  { value: "passe", label: "Passe" }, { value: "redouble", label: "Redouble" }, { value: "quitte", label: "Quitte l'école" },
];

export type YearEndRow = {
  student_id: string; last_name: string; post_name: string | null; first_name: string | null;
  matricule: string; decision: Decision; next_class: string;
};
export type Overview = {
  year: string; next_year: string; possible_from: string; today: string; possible: boolean;
  students: number; passe: number; redouble: number; quitte: number; a_placer: number; termine: number;
  classes: { code: string; students: number; capacity: number; over: boolean }[];
};

/** « 02/07/2027 » */
export function frenchDate(day: string): string {
  const [y, m, d] = day.split("-");
  return `${d}/${m}/${y}`;
}

/** Ce qui empêche la clôture (vide : rien) */
export function blockers(o: Overview): string[] {
  const out: string[] = [];
  if (!o.possible) out.push(`La clôture sera possible à partir du ${frenchDate(o.possible_from)} (fin de l'année scolaire).`);
  for (const c of o.classes.filter((c) => c.over)) {
    out.push(`${c.code} aurait ${c.students} élèves pour ${c.capacity} places : ajoutez une section ou augmentez l'effectif.`);
  }
  return out;
}

/** Nombre de choix différents de « passe » dans une classe */
export function exceptions(rows: YearEndRow[]): number {
  return rows.filter((r) => r.decision !== "passe").length;
}
