import { describe, expect, it } from "vitest";
import {
  addMember, type AppMeta, chooseFirstPassword, DbRefusal, formatTempPassword, generateTempPassword,
  mustChangePassword, resetMemberMfa, resetMemberPassword, type TeamDeps, tempPasswordExpired, tempPasswordMeta,
} from "./flows";
import { login, type AuthDeps } from "../auth/flows";
import { canManageMember, manageableRoles } from "./roles";

const SECRET = "secret-de-test-fictif-0123456789abcdef";
const SCHOOL = "11111111-1111-1111-1111-111111111111";

/** Faux Supabase (données fictives) : la « base » refuse ce qu'elle refuserait vraiment. */
function fakeTeam(opts: { refuse?: string; failProfile?: boolean; refuseInvite?: string } = {}) {
  const users = new Map<string, { id: string; password: string; meta: AppMeta }>();
  const log: string[] = [];
  const invites = new Map<string, { phone: string; full_name: string }>();
  let n = 0;
  const deps: TeamDeps = {
    authorizeNewMember: async (_s, phone, fullName) => {
      if (opts.refuse) throw new DbRefusal(opts.refuse);
      const id = `inv${++n}`; invites.set(id, { phone, full_name: fullName }); return id;
    },
    inviteExistingMember: async (_s, phone) => {
      if (opts.refuseInvite) throw new DbRefusal(opts.refuseInvite);
      log.push(`invité ${phone}`); return "invitation";
    },
    authorizePasswordReset: async (_s, target) => {
      if (opts.refuse) throw new DbRefusal(opts.refuse);
      log.push(`autorisé ${target}`); return `reset-${target}`;
    },
    authorizeMfaReset: async (_s, target) => {
      if (opts.refuse) throw new DbRefusal(opts.refuse);
      return `mfa-${target}`;
    },
    inviteDetails: async (id) => invites.get(id) ?? null,
    createAuthUser: async (loginId, password, meta) => {
      const id = `u${++n}`; users.set(loginId, { id, password, meta }); log.push(`créé ${loginId}`); return id;
    },
    deleteAuthUser: async (id) => {
      for (const [k, v] of users) if (v.id === id) users.delete(k);
      log.push(`supprimé ${id}`);
    },
    createProfile: async () => { if (opts.failProfile) throw new Error("panne"); },
    completeNewMember: async (invite, userId) => { log.push(`rattaché ${userId} (${invite})`); },
    level1ResetTarget: async (reset) => reset.replace("reset-", ""),
    setTempPassword: async (userId, password, meta) => {
      for (const v of users.values()) if (v.id === userId) { v.password = password; v.meta = meta; }
      log.push(`provisoire ${userId}`);
    },
    completePasswordReset: async (reset) => { log.push(`terminé ${reset}`); },
    revokeSessions: async (userId) => { log.push(`sessions fermées ${userId}`); },
    completeMfaReset: async (reset) => { log.push(`double auth retirée ${reset}`); },
  };
  return { deps, users, log };
}

const input = { school: SCHOOL, phone: "0971234567", fullName: "  Enseignant   Fictif ", role: "enseignant" };

describe("mot de passe provisoire", () => {
  it("12 chiffres, affichés par groupes de 4", () => {
    const p = generateTempPassword();
    expect(p).toMatch(/^\d{12}$/);
    expect(formatTempPassword("482109375521")).toBe("4821 0937 5521");
  });
  it("valable 72 heures", () => {
    const now = new Date("2026-12-07T08:00:00Z");
    const meta = tempPasswordMeta(now);
    expect(mustChangePassword(meta)).toBe(true);
    expect(tempPasswordExpired(meta, new Date("2026-12-10T07:59:00Z"))).toBe(false);
    expect(tempPasswordExpired(meta, new Date("2026-12-10T08:01:00Z"))).toBe(true);
    expect(tempPasswordExpired({ must_change_password: false }, now)).toBe(false);
  });
});

describe("ajout d'un membre", () => {
  it("crée le compte avec un mot de passe provisoire et le drapeau « à changer »", async () => {
    const f = fakeTeam();
    const r = await addMember(f.deps, SECRET, input);
    expect(r).toMatchObject({ ok: true, phone: "+243971234567", fullName: "Enseignant Fictif" });
    if (!r.ok || "invited" in r) throw new Error("attendu : compte créé");
    const u = f.users.get("243971234567@telephone.smartpresence.invalid")!;
    expect(u.password).toBe(r.password);
    expect(u.meta.must_change_password).toBe(true);
    expect(f.log.some((l) => l.startsWith("rattaché"))).toBe(true);
  });

  it("refus de la base (droits) : message montré, rien n'est créé", async () => {
    const f = fakeTeam({ refuse: "Vous ne pouvez pas ajouter une personne avec ce rôle" });
    expect(await addMember(f.deps, SECRET, input)).toEqual({ ok: false, error: "Vous ne pouvez pas ajouter une personne avec ce rôle" });
    expect(f.users.size).toBe(0);
  });

  it("numéro déjà inscrit (autre école) : invitation, aucun compte ni mot de passe créé", async () => {
    const f = fakeTeam({ refuse: "Ce numéro a déjà un compte SMART PRESENCE" });
    const r = await addMember(f.deps, SECRET, input);
    expect(r).toEqual({ ok: true, invited: true, phone: "+243971234567", fullName: "Enseignant Fictif" });
    expect(f.users.size).toBe(0);
    expect(f.log).toEqual(["invité +243971234567"]);
  });

  it("invitation refusée par la base (déjà membre) : message montré", async () => {
    const f = fakeTeam({ refuse: "Ce numéro a déjà un compte SMART PRESENCE", refuseInvite: "Cette personne fait déjà partie de l'équipe" });
    expect(await addMember(f.deps, SECRET, input)).toMatchObject({ ok: false, error: "Cette personne fait déjà partie de l'équipe" });
  });

  it("rôle propriétaire ou inconnu refusé avant tout appel", async () => {
    const f = fakeTeam();
    expect(await addMember(f.deps, SECRET, { ...input, role: "proprietaire" })).toMatchObject({ ok: false, field: "role" });
    expect(f.log).toHaveLength(0);
  });

  it("numéro invalide refusé", async () => {
    expect(await addMember(fakeTeam().deps, SECRET, { ...input, phone: "123" })).toMatchObject({ ok: false, field: "phone" });
  });

  it("si le rattachement échoue, le compte est supprimé", async () => {
    const f = fakeTeam({ failProfile: true });
    expect(await addMember(f.deps, SECRET, input)).toMatchObject({ ok: false });
    expect(f.users.size).toBe(0);
    expect(f.log.some((l) => l.startsWith("supprimé"))).toBe(true);
  });
});

describe("le membre se connecte avec le mot de passe provisoire", () => {
  it("accepté même tapé avec des espaces, en une seule tentative", async () => {
    const attempts: boolean[] = [];
    const deps = {
      rateCheck: async () => ({ allowed: true, retryAfterSeconds: 0 }),
      recordAttempt: async (_k: string, _p: string | null, _d: string | null, _i: string | null, ok: boolean) => { attempts.push(ok); },
      signIn: async (_id: string, pw: string) => pw === "482109375521",
    } as unknown as AuthDeps;
    const ctx = { deviceHash: null, ipHash: null, ip: null, secret: SECRET };
    expect(await login(deps, ctx, { phone: "0971234567", password: "4821 0937 5521" })).toEqual({ ok: true });
    expect(attempts).toEqual([true]);
  });
});

describe("réinitialisation par un administrateur (niveau 1)", () => {
  it("nouveau mot de passe provisoire, demande terminée, appareils déconnectés", async () => {
    const f = fakeTeam();
    const r = await resetMemberPassword(f.deps, SCHOOL, "u7");
    expect(r.ok).toBe(true);
    expect(f.log).toEqual(["autorisé u7", "provisoire u7", "terminé reset-u7", "sessions fermées u7"]);
  });
  it("refus de la base : rien n'est changé", async () => {
    const f = fakeTeam({ refuse: "Vous ne pouvez pas réinitialiser le mot de passe de ce membre" });
    expect(await resetMemberPassword(f.deps, SCHOOL, "u7")).toMatchObject({ ok: false, error: /ce membre/ });
    expect(f.log).toHaveLength(0);
  });
});

describe("retrait de la double authentification", () => {
  it("exécuté seulement après l'autorisation de la base", async () => {
    const f = fakeTeam();
    expect(await resetMemberMfa(f.deps, SCHOOL, "u9")).toEqual({ ok: true });
    expect(f.log).toEqual(["double auth retirée mfa-u9"]);
    const g = fakeTeam({ refuse: "Vous ne pouvez pas retirer la double authentification de ce membre" });
    expect(await resetMemberMfa(g.deps, SCHOOL, "u9")).toMatchObject({ ok: false });
    expect(g.log).toHaveLength(0);
  });
});

describe("premier mot de passe", () => {
  const deps = () => {
    const log: string[] = [];
    return { log, deps: {
      setPassword: async () => { log.push("mot de passe"); },
      replaceRecoveryCodes: async (_u: string, h: string[]) => { log.push(`${h.length} codes`); },
      recordFirstPassword: async () => { log.push("journal"); },
    } };
  };
  const base = { userId: "u1", phone: "+243971234567", fullName: "Enseignant Fictif" };

  it("mot de passe à soi → 8 codes de secours", async () => {
    const d = deps();
    const r = await chooseFirstPassword(d.deps, SECRET, { ...base, password: "riviere verte de matadi", confirm: "riviere verte de matadi" });
    expect(r.ok && r.codes.length).toBe(8);
    expect(d.log).toEqual(["mot de passe", "8 codes", "journal"]);
  });
  it("refuse de garder un mot de passe en chiffres seulement", async () => {
    const d = deps();
    const r = await chooseFirstPassword(d.deps, SECRET, { ...base, password: "482109375521", confirm: "482109375521" });
    expect(r).toMatchObject({ ok: false, field: "password" });
    expect(d.log).toHaveLength(0);
  });
  it("refuse deux mots de passe différents", async () => {
    const r = await chooseFirstPassword(deps().deps, SECRET, { ...base, password: "riviere verte de matadi", confirm: "autre" });
    expect(r).toMatchObject({ ok: false, field: "confirm" });
  });
});

describe("qui gère qui (affichage ; la base décide en dernier)", () => {
  it("propriétaire : tout sauf propriétaire ; administrateur : ni propriétaire ni administrateur", () => {
    expect(manageableRoles("proprietaire")).toContain("administrateur");
    expect(canManageMember("administrateur", "administrateur")).toBe(false);
    expect(canManageMember("administrateur", "proprietaire")).toBe(false);
    expect(canManageMember("administrateur", "enseignant")).toBe(true);
    expect(manageableRoles("secretariat")).toEqual([]);
  });
});
