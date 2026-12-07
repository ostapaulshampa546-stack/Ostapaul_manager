/** Noms des classes, en clair et en code (même code que la base : private.class_code). */
export type Cycle = "P" | "E" | "H";
export type ClassLike = { cycle: Cycle; level: number; section: string; option_code?: string | null };

export const CYCLES: { value: Cycle; label: string; levels: number[] }[] = [
  { value: "P", label: "Primaire", levels: [1, 2, 3, 4, 5, 6] },
  { value: "E", label: "Éducation de base (7e - 8e)", levels: [7, 8] },
  { value: "H", label: "Humanités", levels: [1, 2, 3, 4] },
];

const ordinal = (n: number) => (n === 1 ? "1re" : `${n}e`);

export function classLabel(c: ClassLike): string {
  if (c.cycle === "P") return `${ordinal(c.level)} primaire ${c.section}`;
  if (c.cycle === "E") return `${c.level}e EB ${c.section}`;
  return `${ordinal(c.level)} humanités ${c.option_code ?? "?"} ${c.section}`;
}

export function classCode(c: ClassLike): string {
  return c.cycle === "H" ? `${c.level}H-${c.option_code ?? "?"}-${c.section}` : `${c.level}${c.cycle}${c.section}`;
}

/** Tri : primaire, éducation de base, humanités ; puis niveau, option, section. */
export function compareClasses(a: ClassLike, b: ClassLike): number {
  const order = { P: 0, E: 1, H: 2 } as const;
  return order[a.cycle] - order[b.cycle] || a.level - b.level
    || (a.option_code ?? "").localeCompare(b.option_code ?? "") || a.section.localeCompare(b.section);
}

export function yearLabel(startYear: number): string {
  return `${startYear}-${startYear + 1}`;
}

/** Année scolaire en cours : à partir d'août, c'est la nouvelle année. */
export function currentStartYear(today = new Date()): number {
  return today.getMonth() >= 7 ? today.getFullYear() : today.getFullYear() - 1;
}

export const ROLE_LABELS: Record<string, string> = {
  proprietaire: "Propriétaire", administrateur: "Administrateur", secretariat: "Secrétariat",
  enseignant: "Enseignant", agent_scan: "Agent de scan",
};
