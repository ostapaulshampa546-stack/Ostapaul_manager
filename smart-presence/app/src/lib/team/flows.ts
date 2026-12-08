/**
 * Équipe de l'école (étape 4b) : ajout d'un membre, mot de passe provisoire,
 * réinitialisation niveau 1, retrait de la double authentification, premier mot de passe.
 *
 * Les droits sont vérifiés par la BASE avec le jeton de la personne connectée
 * (fonctions authorize_*). Le serveur n'exécute ensuite que ce qui a été autorisé.
 */
import { randomInt } from "node:crypto";
import { checkPassword } from "../security/password";
import { loginIdForPhone, normalizePhone } from "../security/phone";
import { generateRecoveryCodes, hmacHex, normalizeRecoveryCode } from "../security/secrets";

export const TEMP_PASSWORD_HOURS = 72;
export const MEMBER_ROLES = ["administrateur", "secretariat", "enseignant", "agent_scan"] as const;
export type MemberRole = (typeof MEMBER_ROLES)[number];

/** Erreur renvoyée par la base, déjà traduite en message simple. */
export class DbRefusal extends Error {}

export type AppMeta = { must_change_password: boolean; temp_password_until: string | null };

export interface TeamDeps {
  // appels avec le jeton de la personne connectée (droits vérifiés par la base)
  authorizeNewMember(school: string, phone: string, fullName: string, role: MemberRole): Promise<string>;
  authorizePasswordReset(school: string, target: string): Promise<string>;
  authorizeMfaReset(school: string, target: string): Promise<string>;
  /** Le numéro a déjà un compte : invitation que la personne doit accepter (2e école) */
  inviteExistingMember(school: string, phone: string, fullName: string, role: MemberRole): Promise<string>;
  // appels serveur, seulement après une autorisation
  inviteDetails(invite: string): Promise<{ phone: string; full_name: string } | null>;
  createAuthUser(loginId: string, password: string, meta: AppMeta): Promise<string>;
  deleteAuthUser(userId: string): Promise<void>;
  createProfile(userId: string, phone: string, fullName: string, codeHashes: string[]): Promise<void>;
  completeNewMember(invite: string, userId: string): Promise<void>;
  level1ResetTarget(reset: string): Promise<string | null>;
  setTempPassword(userId: string, password: string, meta: AppMeta): Promise<void>;
  completePasswordReset(reset: string): Promise<void>;
  revokeSessions(userId: string): Promise<void>;
  completeMfaReset(reset: string): Promise<void>;
}

export interface FirstPasswordDeps {
  setPassword(userId: string, password: string): Promise<void>;   // efface aussi le drapeau « provisoire »
  replaceRecoveryCodes(userId: string, codeHashes: string[]): Promise<void>;
  recordFirstPassword(userId: string): Promise<void>;
}

type Failure = { ok: false; error: string; field?: string };
const SERVER = "Le service est momentanément indisponible. Réessayez dans quelques minutes.";

// ---------------------------------------------------------------------------
/** 12 chiffres, faciles à dicter et à taper sur un téléphone. Valable 72 heures. */
export function generateTempPassword(): string {
  let s = "";
  for (let i = 0; i < 12; i++) s += String(randomInt(10));
  return s;
}

/** Affichage par groupes de 4 : 4821 0937 5521 */
export function formatTempPassword(p: string): string {
  return p.replace(/(\d{4})(?=\d)/g, "$1 ");
}

export function tempPasswordMeta(now = new Date()): AppMeta {
  return { must_change_password: true,
           temp_password_until: new Date(now.getTime() + TEMP_PASSWORD_HOURS * 3600_000).toISOString() };
}

export function mustChangePassword(meta: Record<string, unknown> | undefined | null): boolean {
  return meta?.must_change_password === true;
}

export function tempPasswordExpired(meta: Record<string, unknown> | undefined | null, now = new Date()): boolean {
  if (!mustChangePassword(meta)) return false;
  const until = typeof meta?.temp_password_until === "string" ? Date.parse(meta.temp_password_until) : NaN;
  return !Number.isFinite(until) || until < now.getTime();
}

/** Codes de secours provisoires, jetés aussitôt : les vrais sont donnés au premier mot de passe. */
function throwawayCodeHashes(secret: string): string[] {
  return generateRecoveryCodes().map((c) => hmacHex("code-secours", normalizeRecoveryCode(c)!, secret));
}

async function refusal<T>(p: Promise<T>): Promise<{ ok: true; value: T } | Failure> {
  try { return { ok: true, value: await p }; }
  catch (e) { return { ok: false, error: e instanceof DbRefusal ? e.message : SERVER }; }
}

// ---------------------------------------------------------------------------
export type AddMemberInput = { school: string; phone: string; fullName: string; role: string };
export type TempPasswordResult = { ok: true; password: string; phone: string; fullName: string };
export type InvitedResult = { ok: true; invited: true; phone: string; fullName: string };
export const ALREADY_HAS_ACCOUNT = /déjà un compte/;

export async function addMember(deps: TeamDeps, secret: string, input: AddMemberInput): Promise<TempPasswordResult | InvitedResult | Failure> {
  const fullName = input.fullName.trim().replace(/\s+/g, " ");
  if (fullName.length < 2 || fullName.length > 120) {
    return { ok: false, error: "Écrivez le nom complet (2 caractères au moins).", field: "fullName" };
  }
  const phone = normalizePhone(input.phone);
  if (!phone) return { ok: false, error: "Numéro invalide. Exemple : 0812345678.", field: "phone" };
  if (!(MEMBER_ROLES as readonly string[]).includes(input.role)) {
    return { ok: false, error: "Choisissez le rôle.", field: "role" };
  }

  const role = input.role as MemberRole;
  const auth = await refusal(deps.authorizeNewMember(input.school, phone, fullName, role));
  if (!auth.ok) {
    // Numéro déjà inscrit (personne d'une autre école) : on l'invite, elle accepte depuis son compte
    if (!ALREADY_HAS_ACCOUNT.test(auth.error)) return auth;
    const inv = await refusal(deps.inviteExistingMember(input.school, phone, fullName, role));
    if (!inv.ok) return { ...inv, field: undefined };
    return { ok: true, invited: true, phone, fullName };
  }
  const invite = auth.value;

  try {
    const details = await deps.inviteDetails(invite);
    if (!details) return { ok: false, error: SERVER };
    const password = generateTempPassword();
    const userId = await deps.createAuthUser(loginIdForPhone(details.phone), password, tempPasswordMeta());
    try {
      await deps.createProfile(userId, details.phone, details.full_name, throwawayCodeHashes(secret));
      await deps.completeNewMember(invite, userId);
    } catch {
      await deps.deleteAuthUser(userId).catch(() => undefined);   // pas de compte à moitié créé
      return { ok: false, error: SERVER };
    }
    return { ok: true, password, phone: details.phone, fullName: details.full_name };
  } catch {
    return { ok: false, error: SERVER };
  }
}

// ---------------------------------------------------------------------------
export async function resetMemberPassword(deps: TeamDeps, school: string, target: string): Promise<{ ok: true; password: string } | Failure> {
  const auth = await refusal(deps.authorizePasswordReset(school, target));
  if (!auth.ok) return auth;
  try {
    const userId = await deps.level1ResetTarget(auth.value);
    if (userId !== target) return { ok: false, error: SERVER };
    const password = generateTempPassword();
    await deps.setTempPassword(userId, password, tempPasswordMeta());
    await deps.completePasswordReset(auth.value);
    await deps.revokeSessions(userId);          // ses appareils sont déconnectés
    return { ok: true, password };
  } catch {
    return { ok: false, error: SERVER };
  }
}

export async function resetMemberMfa(deps: TeamDeps, school: string, target: string): Promise<{ ok: true } | Failure> {
  const auth = await refusal(deps.authorizeMfaReset(school, target));
  if (!auth.ok) return auth;
  try {
    await deps.completeMfaReset(auth.value);    // facteurs supprimés + sessions fermées (dans la base)
    return { ok: true };
  } catch {
    return { ok: false, error: SERVER };
  }
}

// ---------------------------------------------------------------------------
export type FirstPasswordInput = { userId: string; phone: string; fullName: string; password: string; confirm: string };

export async function chooseFirstPassword(deps: FirstPasswordDeps, secret: string, input: FirstPasswordInput):
  Promise<{ ok: true; codes: string[] } | Failure> {
  const errors = checkPassword(input.password, { phone: input.phone, fullName: input.fullName });
  if (/^[\d\s-]+$/.test(input.password)) errors.unshift("Choisissez un mot de passe à vous, pas seulement des chiffres.");
  if (errors.length) return { ok: false, error: errors.join(" "), field: "password" };
  if (input.password !== input.confirm) {
    return { ok: false, error: "Les deux mots de passe ne sont pas identiques.", field: "confirm" };
  }
  try {
    await deps.setPassword(input.userId, input.password);
    const codes = generateRecoveryCodes();
    await deps.replaceRecoveryCodes(input.userId,
      codes.map((c) => hmacHex("code-secours", normalizeRecoveryCode(c)!, secret)));
    await deps.recordFirstPassword(input.userId);
    return { ok: true, codes };
  } catch {
    return { ok: false, error: SERVER };
  }
}
