"use server";
import { revalidatePath } from "next/cache";
import { friendlyDbError } from "@/lib/school/errors";
import { loadRollCall, type RollCall } from "@/lib/scan/rollcall";
import type { RosterEntry, SyncReply } from "@/lib/scan/offline";
import type { ScanRow } from "@/lib/scan/result";
import { PHOTO_BUCKET } from "@/lib/students/photo";
import { adminClient, sessionClient } from "@/lib/supabase/server";

export type ScanReply =
  | { ok: true; row: ScanRow; photo: string | null }
  | { ok: false; error: string; retry?: boolean };

const UUID = /^[0-9a-f-]{36}$/;
const DEVICE = /^[A-Za-z0-9_-]{8,64}$/;

/**
 * Un scan en ligne. La base vérifie le rôle, la carte et l'heure (serveur).
 * La photo est remise seulement si la base vient de reconnaître l'élève : l'agent compare.
 * Le code de la carte n'est jamais écrit dans les journaux.
 */
export async function scanAction(school: string, token: string, device: string, withPhoto: boolean,
                                 klass: string | null = null): Promise<ScanReply> {
  if (!UUID.test(school) || !DEVICE.test(device) || (klass !== null && !UUID.test(klass))) {
    return { ok: false, error: "Page invalide : rechargez." };
  }
  const code = String(token ?? "").trim().slice(0, 200);
  const { data, error } = await (await sessionClient()).rpc("scan_card", { p_school: school, p_token: code, p_device: device, p_class: klass });
  if (error) {
    const msg = friendlyDbError(error.message);
    // panne du service (pas un refus de la base) : le téléphone gardera le scan
    return { ok: false, error: msg, retry: msg.startsWith("Le service est momentanément indisponible") };
  }
  const { photo_path, ...row } = data as ScanRow & { photo_path?: string | null };
  let photo: string | null = null;
  if (withPhoto && photo_path && row.result !== "carte_inconnue") {
    try {
      const file = await adminClient().storage.from(PHOTO_BUCKET).download(photo_path);
      if (file.data) photo = `data:image/jpeg;base64,${Buffer.from(await file.data.arrayBuffer()).toString("base64")}`;
    } catch { photo = null; }
  }
  return { ok: true, row, photo };
}

export async function scanCountAction(school: string): Promise<{ present: number; retard: number; total: number } | null> {
  if (!UUID.test(school)) return null;
  const { data } = await (await sessionClient()).rpc("scan_today", { p_school: school });
  const r = Array.isArray(data) ? data[0] : null;
  return r ? { present: r.present, retard: r.retard, total: r.total } : null;
}

// ---------------------------------------------------------------------------
// Sans internet (étape 5b)

/** Liste de l'école pour le téléphone : empreinte des cartes → nom, classe (pas de photo) */
export async function rosterAction(school: string, klass: string | null = null): Promise<{ ok: true; entries: Record<string, RosterEntry> } | { ok: false; error: string }> {
  if (!UUID.test(school) || (klass !== null && !UUID.test(klass))) return { ok: false, error: "Page invalide : rechargez." };
  const { data, error } = await (await sessionClient()).rpc("scan_roster", { p_school: school, p_class: klass });
  if (error) return { ok: false, error: friendlyDbError(error.message) };
  const entries: Record<string, RosterEntry> = {};
  for (const r of (data ?? []) as (RosterEntry & { card_hash: string })[]) {
    const { card_hash, ...e } = r;
    entries[card_hash] = e;
  }
  return { ok: true, entries };
}

/** Envoi des scans faits sans internet. L'heure du téléphone est corrigée par la base. */
export async function syncAction(school: string, device: string, phoneNow: string,
                                 scans: { id: string; token: string; at: string }[], klass: string | null = null): Promise<{ ok: true; replies: SyncReply[] } | { ok: false; error: string; retry?: boolean }> {
  if (!UUID.test(school) || !DEVICE.test(device) || !Array.isArray(scans) || scans.length > 200
      || (klass !== null && !UUID.test(klass))) {
    return { ok: false, error: "Envoi invalide." };
  }
  const clean = scans.map((s) => ({ id: String(s.id).slice(0, 40), token: String(s.token).slice(0, 200), at: String(s.at).slice(0, 40) }));
  const { data, error } = await (await sessionClient()).rpc("sync_offline_scans", {
    p_school: school, p_device: device, p_phone_now: phoneNow, p_scans: clean, p_class: klass,
  });
  if (error) {
    const msg = friendlyDbError(error.message);
    return { ok: false, error: msg, retry: msg.startsWith("Le service est momentanément indisponible") };
  }
  return { ok: true, replies: (data ?? []) as SyncReply[] };
}

// ---------------------------------------------------------------------------
// Appel en classe (étape 5c)

/** Liste de la classe pendant l'appel (relue après chaque scan) */
export async function rollCallAction(school: string, klass: string): Promise<RollCall | null> {
  if (!UUID.test(school) || !UUID.test(klass)) return null;
  return loadRollCall(school, klass);
}

/** Fin de l'appel : les élèves non scannés sont notés absents */
export async function closeRollCallAction(school: string, klass: string): Promise<{ ok: true; absents: number } | { ok: false; error: string }> {
  if (!UUID.test(school) || !UUID.test(klass)) return { ok: false, error: "Page invalide : rechargez." };
  const { data, error } = await (await sessionClient()).rpc("close_roll_call", { p_class: klass });
  if (error) return { ok: false, error: friendlyDbError(error.message) };
  revalidatePath(`/ecole/${school}/appel`);
  return { ok: true, absents: Number(data ?? 0) };
}
