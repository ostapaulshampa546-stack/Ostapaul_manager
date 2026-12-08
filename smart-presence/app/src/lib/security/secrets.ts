import { createHmac, randomInt } from "node:crypto";

/**
 * Empreintes HMAC-SHA256 avec un secret serveur (variable SP_HMAC_SECRET),
 * qui n'est JAMAIS stocké dans la base. Un préfixe sépare les usages.
 */
export type HmacPurpose = "code-secours" | "appareil" | "adresse";

export function hmac(purpose: HmacPurpose, value: string, secret: string): Buffer {
  if (!secret || secret.length < 32) {
    throw new Error("SP_HMAC_SECRET manquant ou trop court (32 caractères minimum)");
  }
  return createHmac("sha256", secret).update(`smart-presence:${purpose}:${value}`).digest();
}

/** Format attendu par Postgres pour un bytea envoyé en JSON : "\\x…" */
export function toBytea(buf: Buffer): string {
  return "\\x" + buf.toString("hex");
}

// ---------------------------------------------------------------------------
// Codes de secours : 8 codes, 10 caractères, à usage unique
// Alphabet sans caractères ambigus (pas de 0/O, 1/I/L) : 31 signes, ~49 bits par code
// ---------------------------------------------------------------------------
export const RECOVERY_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
export const RECOVERY_CODE_COUNT = 8;

export function generateRecoveryCodes(count = RECOVERY_CODE_COUNT): string[] {
  const codes = new Set<string>();
  while (codes.size < count) {
    let raw = "";
    for (let i = 0; i < 10; i++) raw += RECOVERY_ALPHABET[randomInt(RECOVERY_ALPHABET.length)];
    codes.add(`${raw.slice(0, 5)}-${raw.slice(5)}`);
  }
  return [...codes];
}

/** Ce que tape l'utilisateur : minuscules, espaces et tirets acceptés. */
export function normalizeRecoveryCode(input: string): string | null {
  const c = input.toUpperCase().replace(/[\s-]/g, "");
  if (c.length !== 10) return null;
  for (const ch of c) if (!RECOVERY_ALPHABET.includes(ch)) return null;
  return c;
}

export function hashRecoveryCode(input: string, secret: string): Buffer | null {
  const c = normalizeRecoveryCode(input);
  return c ? hmac("code-secours", c, secret) : null;
}

/** Empreinte en hexadécimal (format attendu par les relais sp_srv_ de la base). */
export function hmacHex(purpose: HmacPurpose, value: string, secret: string): string {
  return hmac(purpose, value, secret).toString("hex");
}
