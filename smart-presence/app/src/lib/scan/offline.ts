/**
 * Scan sans internet (étape 5b) — partie pure, testée.
 * Le téléphone garde la liste de l'école (empreinte des cartes → nom, classe) et une file de scans
 * « À confirmer », envoyée au retour d'internet. Jamais de photo sur le téléphone.
 */
import { classCode, type Cycle } from "../school/labels";
import { localTime, REVOKED, type ScanRow, type ScanView } from "./result";

export type RosterEntry = {
  last_name: string; post_name: string | null; first_name: string | null; matricule: string;
  cycle: Cycle; level: number; section: string; option_code: string | null; expires_at: string;
};
export type Roster = { savedAt: string; entries: Record<string, RosterEntry> };
export type QueuedScan = { id: string; token: string; hash: string; at: string };
export type SyncReply = (ScanRow & { id: string }) | { id: string; refus: string };

export const MAX_BATCH = 200;
export const ROSTER_MAX_AGE_H = 24;

/** Jour et heure locale de l'école */
export function localDay(iso: string, timeZone: string): string {
  return new Date(iso).toLocaleDateString("fr-CA", { timeZone });   // AAAA-MM-JJ
}

/** Même règle que la base : retard à partir de l'heure de retard + 1 minute */
export function isLate(iso: string, timeZone: string, lateTime: string): boolean {
  return localTime(iso, timeZone) > lateTime.slice(0, 5);
}

export function rosterIsOld(r: Roster | null, now = new Date()): boolean {
  return !r || now.getTime() - Date.parse(r.savedAt) > ROSTER_MAX_AGE_H * 3600_000;
}

/** Ce que voit l'agent sans internet */
export function offlineView(entry: RosterEntry | undefined, at: string, queue: QueuedScan[], hash: string,
                            timeZone: string, lateTime: string, call?: { closedAt: string | null }): ScanView {
  const time = localTime(at, timeZone);
  const earlier = queue.find((q) => q.hash === hash && localDay(q.at, timeZone) === localDay(at, timeZone));
  if (!entry) {
    return { code: "a_confirmer", tone: "attente", title: "À confirmer", name: null, classCode: null, matricule: null, time,
             detail: call
        ? "Carte absente de la liste de la classe (autre classe, nouvelle ou annulée). Vérifiée au retour d'internet."
        : "Carte absente de la liste du téléphone (nouvelle, annulée ou d'une autre école). Vérifiée au retour d'internet." };
  }
  const name = [entry.last_name, entry.post_name, entry.first_name].filter(Boolean).join(" ");
  const cls = classCode({ cycle: entry.cycle, level: entry.level, section: entry.section, option_code: entry.option_code });
  const base = { code: "a_confirmer" as const, tone: "attente" as const, name, classCode: cls, matricule: entry.matricule };
  if (earlier) {
    return { ...base, title: "Déjà scanné", time: localTime(earlier.at, timeZone),
             detail: `Déjà passé à ${localTime(earlier.at, timeZone)} (à confirmer).` };
  }
  if (Date.parse(entry.expires_at) <= Date.parse(at)) {
    return { ...base, title: "Carte expirée", tone: "attente", time, detail: "Carte d'une année passée (à confirmer)." };
  }
  // appel en classe : en retard seulement après la fin de l'appel
  const late = call ? call.closedAt !== null && Date.parse(at) > Date.parse(call.closedAt) : isLate(at, timeZone, lateTime);
  return { ...base, title: "À confirmer", time,
           detail: `${late ? "En retard" : "Présent"} à ${time} (heure du téléphone). Envoyé au retour d'internet.` };
}

/** Problèmes à signaler à l'agent après l'envoi (cartes annulées surtout) */
export function problemsOf(replies: SyncReply[], queue: QueuedScan[], timeZone: string): string[] {
  const byId = new Map(queue.map((q) => [q.id, q]));
  const out: string[] = [];
  for (const r of replies) {
    const when = byId.get(r.id) ? localTime(byId.get(r.id)!.at, timeZone) : "";
    if ("refus" in r) { out.push(`Scan de ${when} refusé : ${r.refus}`); continue; }
    const who = r.last_name ? [r.last_name, r.post_name, r.first_name].filter(Boolean).join(" ") : "Carte inconnue";
    if (r.result === "carte_revoquee") out.push(`${who} (${when}) : carte annulée${r.revoked_reason ? ` (${REVOKED[r.revoked_reason] ?? r.revoked_reason})` : ""}. Récupérez la carte.`);
    else if (r.result === "carte_expiree") out.push(`${who} (${when}) : carte expirée.`);
    else if (r.result === "carte_inconnue") out.push(`Scan de ${when} : carte inconnue.`);
  }
  return out;
}
