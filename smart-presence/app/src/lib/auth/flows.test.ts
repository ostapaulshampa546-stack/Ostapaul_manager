import { describe, expect, it } from "vitest";
import { type AuthDeps, login, MESSAGES, recoverWithCode, signup, type RequestContext } from "./flows";
import { hmacHex } from "../security/secrets";

const SECRET = "secret-de-test-fictif-0123456789abcdef";
const ctx: RequestContext = { deviceHash: "a".repeat(64), ipHash: "b".repeat(64), ip: "192.0.2.1", secret: SECRET };

/** Faux Supabase en mémoire (données fictives). */
function fakeDeps(opts: { human?: boolean; failProfile?: boolean } = {}) {
  const users = new Map<string, { id: string; password: string }>();      // loginId → compte
  const profiles = new Map<string, { userId: string; codes: Set<string> }>(); // téléphone → profil
  const attempts: { kind: string; phone: string | null; success: boolean }[] = [];
  const log: string[] = [];
  let n = 0;
  const deps: AuthDeps = {
    verifyHuman: async () => opts.human ?? true,
    rateCheck: async (kind, phone) => {
      const fails = attempts.filter((a) => a.phone === phone && !a.success && kind !== "inscription").length;
      return fails >= 5 ? { allowed: false, retryAfterSeconds: 900 } : { allowed: true, retryAfterSeconds: 0 };
    },
    recordAttempt: async (kind, phone, _d, _i, success) => { attempts.push({ kind, phone, success }); },
    phoneAvailable: async (phone) => !profiles.has(phone),
    createAuthUser: async (loginId, password) => {
      const id = `u${++n}`; users.set(loginId, { id, password }); log.push(`créé ${loginId}`); return id;
    },
    deleteAuthUser: async (id) => {
      for (const [k, v] of users) if (v.id === id) users.delete(k);
      log.push(`supprimé ${id}`);
    },
    createProfile: async (userId, phone, _name, hashes) => {
      if (opts.failProfile) throw new Error("panne");
      profiles.set(phone, { userId, codes: new Set(hashes) });
    },
    signIn: async (loginId, password) => users.get(loginId)?.password === password,
    consumeRecoveryCode: async (phone, hash) => {
      const p = profiles.get(phone);
      if (!p || !p.codes.has(hash)) return null;
      p.codes.delete(hash); return p.userId;
    },
    setPassword: async (userId, password) => {
      for (const v of users.values()) if (v.id === userId) v.password = password;
    },
    revokeSessions: async (userId) => { log.push(`sessions fermées ${userId}`); },
    recordRecoveryReset: async (userId) => { log.push(`journal niveau 2 ${userId}`); },
    replaceRecoveryCodes: async (userId, hashes) => {
      for (const p of profiles.values()) if (p.userId === userId) p.codes = new Set(hashes);
    },
  };
  return { deps, users, profiles, attempts, log };
}

const good = { fullName: "Directeur Fictif", phone: "0812345678", password: "manguier bleu du lundi",
  confirm: "manguier bleu du lundi", robotToken: "jeton" };

describe("inscription", () => {
  it("crée le compte, le profil et donne 8 codes une seule fois", async () => {
    const f = fakeDeps();
    const r = await signup(f.deps, ctx, good);
    expect(r.ok).toBe(true);
    if (!r.ok) return;
    expect(r.codes).toHaveLength(8);
    expect(f.users.has("243812345678@telephone.smartpresence.invalid")).toBe(true);
    // la base ne reçoit que des empreintes, jamais les codes
    const stored = [...f.profiles.get("+243812345678")!.codes];
    expect(stored).toHaveLength(8);
    for (const c of r.codes) expect(stored).not.toContain(c);
    expect(stored).toContain(hmacHex("code-secours", r.codes[0]!.replace("-", ""), SECRET));
  });

  it("refuse un mot de passe courant, sans rien créer", async () => {
    const f = fakeDeps();
    const r = await signup(f.deps, ctx, { ...good, password: "Kinshasa2026", confirm: "Kinshasa2026" });
    expect(r).toMatchObject({ ok: false, field: "password" });
    expect(f.users.size).toBe(0);
  });

  it("refuse deux mots de passe différents", async () => {
    const r = await signup(fakeDeps().deps, ctx, { ...good, confirm: "autre chose ici" });
    expect(r).toMatchObject({ ok: false, error: MESSAGES.mismatch });
  });

  it("refuse un numéro invalide", async () => {
    const r = await signup(fakeDeps().deps, ctx, { ...good, phone: "12345" });
    expect(r).toMatchObject({ ok: false, field: "phone" });
  });

  it("bloque un robot", async () => {
    const f = fakeDeps({ human: false });
    expect(await signup(f.deps, ctx, good)).toMatchObject({ ok: false, error: MESSAGES.robot });
    expect(f.users.size).toBe(0);
  });

  it("numéro unique, quel que soit le format", async () => {
    const f = fakeDeps();
    await signup(f.deps, ctx, good);
    const r = await signup(f.deps, ctx, { ...good, phone: "+243 81 234 5678" });
    expect(r).toMatchObject({ ok: false, error: MESSAGES.phoneTaken });
  });

  it("si le profil échoue, le compte est supprimé (pas de compte à moitié créé)", async () => {
    const f = fakeDeps({ failProfile: true });
    expect(await signup(f.deps, ctx, good)).toMatchObject({ ok: false, error: MESSAGES.server });
    expect(f.users.size).toBe(0);
    expect(f.log.some((l) => l.startsWith("supprimé"))).toBe(true);
  });
});

describe("connexion", () => {
  it("accepte le bon mot de passe, avec le numéro écrit autrement", async () => {
    const f = fakeDeps();
    await signup(f.deps, ctx, good);
    expect(await login(f.deps, ctx, { phone: "+243-81-234-5678", password: good.password })).toEqual({ ok: true });
  });

  it("message identique pour un numéro inconnu ou un mauvais mot de passe", async () => {
    const f = fakeDeps();
    await signup(f.deps, ctx, good);
    const a = await login(f.deps, ctx, { phone: good.phone, password: "faux faux faux" });
    const b = await login(f.deps, ctx, { phone: "0999999999", password: "faux faux faux" });
    expect(a).toEqual({ ok: false, error: MESSAGES.badLogin });
    expect(b).toEqual(a);
  });

  it("bloque après 5 mots de passe faux, même si le 6e est bon", async () => {
    const f = fakeDeps();
    await signup(f.deps, ctx, good);
    for (let i = 0; i < 5; i++) await login(f.deps, ctx, { phone: good.phone, password: "faux faux faux" });
    const r = await login(f.deps, ctx, { phone: good.phone, password: good.password });
    expect(r).toEqual({ ok: false, error: "Trop d'essais. Réessayez dans 15 minute(s)." });
  });
});

describe("mot de passe oublié (niveau 2)", () => {
  it("code de secours + nouveau mot de passe → 8 nouveaux codes, sessions fermées, journal", async () => {
    const f = fakeDeps();
    const s = await signup(f.deps, ctx, good);
    if (!s.ok) throw new Error();
    const r = await recoverWithCode(f.deps, ctx, {
      phone: good.phone, code: s.codes[2]!.toLowerCase(), password: "riviere verte de matadi", confirm: "riviere verte de matadi",
    });
    expect(r.ok).toBe(true);
    if (!r.ok) return;
    expect(r.codes).toHaveLength(8);
    expect(await login(f.deps, ctx, { phone: good.phone, password: "riviere verte de matadi" })).toEqual({ ok: true });
    expect(await login(f.deps, ctx, { phone: good.phone, password: good.password })).toMatchObject({ ok: false });
    expect(f.log).toContain("sessions fermées u1");
    expect(f.log).toContain("journal niveau 2 u1");
    // les anciens codes ne marchent plus
    const again = await recoverWithCode(f.deps, ctx, {
      phone: good.phone, code: s.codes[3]!, password: "autre phrase secrete ici", confirm: "autre phrase secrete ici",
    });
    expect(again).toEqual({ ok: false, error: MESSAGES.badRecovery });
  });

  it("mauvais mot de passe : refusé AVANT d'utiliser le code (le code n'est pas gaspillé)", async () => {
    const f = fakeDeps();
    const s = await signup(f.deps, ctx, good);
    if (!s.ok) throw new Error();
    const r = await recoverWithCode(f.deps, ctx, { phone: good.phone, code: s.codes[0]!, password: "court", confirm: "court" });
    expect(r).toMatchObject({ ok: false, field: "password" });
    expect(f.profiles.get("+243812345678")!.codes.size).toBe(8);
  });

  it("code mal tapé : message clair", async () => {
    const r = await recoverWithCode(fakeDeps().deps, ctx, {
      phone: good.phone, code: "ABC", password: "riviere verte de matadi", confirm: "riviere verte de matadi",
    });
    expect(r).toEqual({ ok: false, error: MESSAGES.code, field: "code" });
  });
});
