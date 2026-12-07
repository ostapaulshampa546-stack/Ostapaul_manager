/**
 * Parcours d'inscription, de connexion et de récupération (niveau 2).
 * Toutes les vérifications ont lieu ici, sur le serveur. Les accès extérieurs
 * (Supabase, Cloudflare) passent par "deps", ce qui permet de tout tester.
 */
import { checkPassword } from "../security/password";
import { loginIdForPhone, normalizePhone } from "../security/phone";
import { generateRecoveryCodes, hmacHex, normalizeRecoveryCode } from "../security/secrets";

export type AttemptKind = "connexion" | "inscription" | "code_secours";

export interface AuthDeps {
  verifyHuman(token: string, ip: string | null): Promise<boolean>;
  rateCheck(kind: AttemptKind, phone: string | null, device: string | null, ip: string | null):
    Promise<{ allowed: boolean; retryAfterSeconds: number }>;
  recordAttempt(kind: AttemptKind, phone: string | null, device: string | null, ip: string | null, success: boolean): Promise<void>;
  phoneAvailable(phone: string): Promise<boolean>;
  createAuthUser(loginId: string, password: string): Promise<string>;
  deleteAuthUser(userId: string): Promise<void>;
  createProfile(userId: string, phone: string, fullName: string, codeHashes: string[]): Promise<void>;
  signIn(loginId: string, password: string): Promise<boolean>;
  consumeRecoveryCode(phone: string, codeHash: string): Promise<string | null>;
  setPassword(userId: string, password: string): Promise<void>;
  revokeSessions(userId: string): Promise<void>;
  recordRecoveryReset(userId: string): Promise<void>;
  replaceRecoveryCodes(userId: string, codeHashes: string[]): Promise<void>;
}

export type RequestContext = {
  deviceHash: string | null;   // empreinte du cookie d'appareil
  ipHash: string | null;       // empreinte de l'adresse
  ip: string | null;           // pour l'anti-robot seulement, jamais enregistrée
  secret: string;              // SP_HMAC_SECRET
};

export type Failure = { ok: false; error: string; field?: string };
export type WithCodes = { ok: true; codes: string[] };

export const MESSAGES = {
  blocked: (s: number) => `Trop d'essais. Réessayez dans ${Math.max(1, Math.ceil(s / 60))} minute(s).`,
  badLogin: "Numéro ou mot de passe incorrect.",
  badRecovery: "Numéro ou code de secours incorrect.",
  phone: "Numéro invalide. Exemple : 0812345678 ou +243 81 234 5678.",
  phoneTaken: "Ce numéro a déjà un compte. Connectez-vous, ou utilisez « Mot de passe oublié ».",
  mismatch: "Les deux mots de passe ne sont pas identiques.",
  name: "Écrivez votre nom complet (2 caractères au moins).",
  robot: "Vérification anti-robot échouée. Réessayez.",
  code: "Code de secours invalide. Format : ABCDE-FGHJK.",
  server: "Le service est momentanément indisponible. Réessayez dans quelques minutes.",
} as const;

function hashCodes(codes: string[], secret: string): string[] {
  return codes.map((c) => hmacHex("code-secours", normalizeRecoveryCode(c)!, secret));
}

// ---------------------------------------------------------------------------
export type SignupInput = { fullName: string; phone: string; password: string; confirm: string; robotToken: string };

export async function signup(deps: AuthDeps, ctx: RequestContext, input: SignupInput): Promise<WithCodes | Failure> {
  const fullName = input.fullName.trim().replace(/\s+/g, " ");
  if (fullName.length < 2 || fullName.length > 120) return { ok: false, error: MESSAGES.name, field: "fullName" };
  const phone = normalizePhone(input.phone);
  if (!phone) return { ok: false, error: MESSAGES.phone, field: "phone" };
  const pwErrors = checkPassword(input.password, { phone, fullName });
  if (pwErrors.length) return { ok: false, error: pwErrors.join(" "), field: "password" };
  if (input.password !== input.confirm) return { ok: false, error: MESSAGES.mismatch, field: "confirm" };

  if (!(await deps.verifyHuman(input.robotToken, ctx.ip))) return { ok: false, error: MESSAGES.robot };

  const limit = await deps.rateCheck("inscription", null, ctx.deviceHash, ctx.ipHash);
  if (!limit.allowed) return { ok: false, error: MESSAGES.blocked(limit.retryAfterSeconds) };
  await deps.recordAttempt("inscription", phone, ctx.deviceHash, ctx.ipHash, true);

  if (!(await deps.phoneAvailable(phone))) return { ok: false, error: MESSAGES.phoneTaken, field: "phone" };

  const loginId = loginIdForPhone(phone);
  let userId: string;
  try {
    userId = await deps.createAuthUser(loginId, input.password);
  } catch {
    return { ok: false, error: MESSAGES.server };
  }
  const codes = generateRecoveryCodes();
  try {
    await deps.createProfile(userId, phone, fullName, hashCodes(codes, ctx.secret));
  } catch {
    await deps.deleteAuthUser(userId).catch(() => undefined);   // pas de compte à moitié créé
    return { ok: false, error: MESSAGES.server };
  }
  await deps.signIn(loginId, input.password).catch(() => false);
  return { ok: true, codes };
}

// ---------------------------------------------------------------------------
export type LoginInput = { phone: string; password: string };

export async function login(deps: AuthDeps, ctx: RequestContext, input: LoginInput): Promise<{ ok: true } | Failure> {
  const phone = normalizePhone(input.phone);
  if (!phone) return { ok: false, error: MESSAGES.phone, field: "phone" };
  if (!input.password) return { ok: false, error: MESSAGES.badLogin };

  const limit = await deps.rateCheck("connexion", phone, ctx.deviceHash, ctx.ipHash);
  if (!limit.allowed) return { ok: false, error: MESSAGES.blocked(limit.retryAfterSeconds) };

  const loginId = loginIdForPhone(phone);
  let success = await deps.signIn(loginId, input.password).catch(() => false);
  // Mot de passe provisoire (12 chiffres) tapé avec des espaces ou des tirets : même tentative
  const digits = input.password.replace(/[\s-]/g, "");
  if (!success && digits !== input.password && /^\d{12}$/.test(digits)) {
    success = await deps.signIn(loginId, digits).catch(() => false);
  }
  await deps.recordAttempt("connexion", phone, ctx.deviceHash, ctx.ipHash, success);
  return success ? { ok: true } : { ok: false, error: MESSAGES.badLogin };
}

// ---------------------------------------------------------------------------
export type RecoverInput = { phone: string; code: string; password: string; confirm: string };

export async function recoverWithCode(deps: AuthDeps, ctx: RequestContext, input: RecoverInput): Promise<WithCodes | Failure> {
  const phone = normalizePhone(input.phone);
  if (!phone) return { ok: false, error: MESSAGES.phone, field: "phone" };
  const code = normalizeRecoveryCode(input.code);
  if (!code) return { ok: false, error: MESSAGES.code, field: "code" };
  const pwErrors = checkPassword(input.password, { phone });
  if (pwErrors.length) return { ok: false, error: pwErrors.join(" "), field: "password" };
  if (input.password !== input.confirm) return { ok: false, error: MESSAGES.mismatch, field: "confirm" };

  const limit = await deps.rateCheck("code_secours", phone, ctx.deviceHash, ctx.ipHash);
  if (!limit.allowed) return { ok: false, error: MESSAGES.blocked(limit.retryAfterSeconds) };

  const userId = await deps.consumeRecoveryCode(phone, hmacHex("code-secours", code, ctx.secret));
  await deps.recordAttempt("code_secours", phone, ctx.deviceHash, ctx.ipHash, userId !== null);
  if (!userId) return { ok: false, error: MESSAGES.badRecovery };

  try {
    await deps.setPassword(userId, input.password);
    await deps.revokeSessions(userId);          // les autres appareils sont déconnectés
    await deps.recordRecoveryReset(userId);
    const codes = generateRecoveryCodes();
    await deps.replaceRecoveryCodes(userId, hashCodes(codes, ctx.secret));
    return { ok: true, codes };
  } catch {
    return { ok: false, error: MESSAGES.server };
  }
}

// ---------------------------------------------------------------------------
export async function regenerateCodes(deps: AuthDeps, ctx: RequestContext, userId: string): Promise<WithCodes | Failure> {
  const codes = generateRecoveryCodes();
  try {
    await deps.replaceRecoveryCodes(userId, hashCodes(codes, ctx.secret));
    return { ok: true, codes };
  } catch {
    return { ok: false, error: MESSAGES.server };
  }
}
