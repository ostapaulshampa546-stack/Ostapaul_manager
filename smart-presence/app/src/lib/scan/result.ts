/**
 * Résultat d'un scan, prêt pour l'écran de l'agent (étape 5a).
 * Six résultats : présent, retard, déjà enregistré, carte expirée, carte inconnue, carte révoquée.
 */
import { classCode, type Cycle } from "../school/labels";

/** Qui scanne (choix de Paul) : pas les enseignants. La base revérifie. */
export const SCAN_ROLES = ["proprietaire", "administrateur", "secretariat", "agent_scan"];

export type ScanCode = "present" | "retard" | "deja_enregistre" | "carte_expiree" | "carte_inconnue" | "carte_revoquee" | "a_confirmer";
export type Tone = "vert" | "orange" | "bleu" | "rouge" | "attente";

/** Ce que la base renvoie (sans le chemin de la photo, retiré par le serveur) */
export type ScanRow = {
  result: ScanCode; student_id?: string; last_name?: string; post_name?: string | null; first_name?: string | null;
  matricule?: string; cycle?: Cycle; level?: number; section?: string; option_code?: string | null;
  status?: "present" | "retard" | "absent" | null; first_at?: string | null; revoked_reason?: string | null;
};

export type ScanView = {
  code: ScanCode; tone: Tone; title: string; detail: string | null;
  name: string | null; classCode: string | null; matricule: string | null; time: string | null;
};

export const REVOKED: Record<string, string> = {
  perdue: "déclarée perdue", volee: "déclarée volée", abimee: "abîmée, remplacée", depart: "l'élève a quitté l'école",
  reimpression: "remplacée par une nouvelle carte", emission: "remplacée par une nouvelle carte",
};

/** Heure locale de l'école, « 07:31 » */
export function localTime(iso: string, timeZone: string): string {
  return new Date(iso).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit", timeZone });
}

export function scanView(r: ScanRow, timeZone: string): ScanView {
  const name = r.last_name ? [r.last_name, r.post_name, r.first_name].filter(Boolean).join(" ") : null;
  const cls = r.cycle && r.level && r.section
    ? classCode({ cycle: r.cycle, level: r.level, section: r.section, option_code: r.option_code }) : null;
  const time = r.first_at ? localTime(r.first_at, timeZone) : null;
  const base = { code: r.result, name, classCode: cls, matricule: r.matricule ?? null, time };
  switch (r.result) {
    case "present": return { ...base, tone: "vert", title: "Présent", detail: time ? `Arrivé à ${time}` : null };
    case "retard": return { ...base, tone: "orange", title: "En retard", detail: time ? `Arrivé à ${time}` : null };
    case "deja_enregistre":
      return { ...base, tone: "bleu", title: "Déjà enregistré",
               detail: time ? `Déjà passé à ${time}${r.status === "retard" ? " (en retard)" : ""}` : null };
    case "carte_expiree":
      return { ...base, tone: "rouge", title: "Carte expirée", detail: "Carte d'une année passée. Envoyez l'élève au secrétariat." };
    case "carte_revoquee":
      return { ...base, tone: "rouge", title: "Carte annulée",
               detail: `Carte ${REVOKED[r.revoked_reason ?? ""] ?? "annulée"}. Gardez-la et envoyez l'élève au secrétariat.` };
    default:
      return { ...base, name: null, classCode: null, matricule: null, time: null, tone: "rouge", title: "Carte inconnue",
               detail: "Ce code n'est pas une carte de cette école. Envoyez l'élève au secrétariat." };
  }
}

/** Le texte lu par la caméra ressemble-t-il à une carte ? (le serveur revérifie) */
export function looksLikeCard(text: string): boolean {
  return /^[A-Za-z0-9_-]{43}$/.test(text.trim());
}
