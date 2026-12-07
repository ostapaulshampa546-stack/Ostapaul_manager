"use server";
import { friendlyDbError } from "@/lib/school/errors";
import type { ScanRow } from "@/lib/scan/result";
import { PHOTO_BUCKET } from "@/lib/students/photo";
import { adminClient, sessionClient } from "@/lib/supabase/server";

export type ScanReply =
  | { ok: true; row: ScanRow; photo: string | null }
  | { ok: false; error: string };

const UUID = /^[0-9a-f-]{36}$/;
const DEVICE = /^[A-Za-z0-9_-]{8,64}$/;

/**
 * Un scan en ligne. La base vérifie le rôle, la carte et l'heure (serveur).
 * La photo est remise seulement si la base vient de reconnaître l'élève : l'agent compare.
 * Le code de la carte n'est jamais écrit dans les journaux.
 */
export async function scanAction(school: string, token: string, device: string, withPhoto: boolean): Promise<ScanReply> {
  if (!UUID.test(school) || !DEVICE.test(device)) return { ok: false, error: "Page invalide : rechargez." };
  const code = String(token ?? "").trim().slice(0, 200);
  const { data, error } = await (await sessionClient()).rpc("scan_card", { p_school: school, p_token: code, p_device: device });
  if (error) return { ok: false, error: friendlyDbError(error.message) };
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
