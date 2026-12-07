/**
 * Qui gère qui (même règle que private.can_manage_role dans la base, qui décide en dernier) :
 *   propriétaire   → administrateurs, secrétariat, enseignants, agents de scan
 *   administrateur → secrétariat, enseignants, agents de scan
 */
export const ROLE_HELP: Record<string, string> = {
  administrateur: "Gère l'école, les classes, les élèves et l'équipe (sauf les autres administrateurs).",
  secretariat: "Inscrit les élèves, imprime les cartes, consulte toutes les présences.",
  enseignant: "Consulte les présences de ses classes seulement.",
  agent_scan: "Scanne les cartes à l'entrée. Ne voit rien d'autre.",
};

export function manageableRoles(viewer: string | null): string[] {
  if (viewer === "proprietaire") return ["administrateur", "secretariat", "enseignant", "agent_scan"];
  if (viewer === "administrateur") return ["secretariat", "enseignant", "agent_scan"];
  return [];
}

export function canManageMember(viewer: string | null, target: string): boolean {
  return manageableRoles(viewer).includes(target);
}
