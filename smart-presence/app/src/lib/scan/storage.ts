/**
 * Données du scan gardées sur le téléphone (navigateur seulement).
 * Liste de l'école et file d'attente, par école. Effacées à la déconnexion.
 */
import type { QueuedScan, Roster } from "./offline";

const LIST = "sp-liste:", QUEUE = "sp-file:", NOTES = "sp-signal:";
export const PAGE_CACHE = "sp-pages";

function read<T>(k: string): T | null {
  try { const v = localStorage.getItem(k); return v ? (JSON.parse(v) as T) : null; } catch { return null; }
}
function write(k: string, v: unknown) {
  try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* téléphone plein : on continue */ }
}

export const loadRoster = (school: string) => read<Roster>(LIST + school);
export const saveRoster = (school: string, r: Roster) => write(LIST + school, r);
export const loadQueue = (school: string) => read<QueuedScan[]>(QUEUE + school) ?? [];
export const saveQueue = (school: string, q: QueuedScan[]) => write(QUEUE + school, q);
export const loadNotes = (school: string) => read<string[]>(NOTES + school) ?? [];
export const saveNotes = (school: string, n: string[]) => write(NOTES + school, n.slice(-50));

/** Nombre de scans pas encore envoyés, toutes écoles */
export function pendingScans(): number {
  let n = 0;
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k?.startsWith(QUEUE)) n += read<QueuedScan[]>(k)?.length ?? 0;
  }
  return n;
}

/** À la déconnexion : liste, file, signalements et pages gardées sont effacés */
export async function clearScanData() {
  const keys: string[] = [];
  for (let i = 0; i < localStorage.length; i++) {
    const k = localStorage.key(i);
    if (k && (k.startsWith(LIST) || k.startsWith(QUEUE) || k.startsWith(NOTES))) keys.push(k);
  }
  keys.forEach((k) => localStorage.removeItem(k));
  try { await caches.delete(PAGE_CACHE); } catch { /* pas de cache */ }
}

/** Empreinte SHA-256 du code de la carte (même calcul que la base) */
export async function sha256Hex(text: string): Promise<string> {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
