import { describe, expect, it } from "vitest";
import { formatPhone, loginIdForPhone, normalizePhone } from "./phone";
import { checkPassword } from "./password";
import {
  generateRecoveryCodes, hashRecoveryCode, hmac, normalizeRecoveryCode, RECOVERY_ALPHABET, toBytea,
} from "./secrets";

const SECRET = "secret-de-test-fictif-0123456789abcdef";

describe("numéro de téléphone", () => {
  it.each([
    ["0812345678", "+243812345678"],
    ["812345678", "+243812345678"],
    ["243812345678", "+243812345678"],
    ["00243 81 234 5678", "+243812345678"],
    ["+243-81-234-5678", "+243812345678"],
    ["(+243) 81.234.5678", "+243812345678"],
  ])("%s → %s", (input, out) => expect(normalizePhone(input)).toBe(out));

  it("refuse les numéros étrangers ou incomplets", () => {
    expect(normalizePhone("+33612345678")).toBeNull();
    expect(normalizePhone("08123")).toBeNull();
    expect(normalizePhone("08123456789")).toBeNull();
  });

  it("affiche lisiblement", () => expect(formatPhone("0812345678")).toBe("+243 81 234 5678"));

  it("identifiant interne caché, identique quel que soit le format tapé", () => {
    expect(loginIdForPhone("0812345678")).toBe("243812345678@telephone.smartpresence.invalid");
    expect(loginIdForPhone("+243 81 234 5678")).toBe(loginIdForPhone("0812345678"));
    expect(() => loginIdForPhone("123")).toThrow();
  });
});

describe("mot de passe", () => {
  it("accepte une phrase à soi", () => {
    expect(checkPassword("manguier bleu du lundi")).toEqual([]);
    expect(checkPassword("Tshopo-2026-Ciel!")).toEqual([]);
  });

  it("10 caractères minimum", () => {
    expect(checkPassword("Kx7#pq2")).toContain("Au moins 10 caractères.");
  });

  it.each(["motdepasse", "MotDePasse2024!", "Kinshasa2026", "azertyuiop", "Jésus-Christ123", "123password!"])(
    "refuse le mot de passe courant « %s »", (pw) => {
      expect(checkPassword(pw).join(" ")).toMatch(/trop courant|suite/);
    });

  it.each(["1234567890", "0987654321", "aaaaaaaaaaaa", "ababababab", "123123123123"])(
    "refuse la suite ou la répétition « %s »", (pw) => {
      expect(checkPassword(pw).length).toBeGreaterThan(0);
    });

  it("refuse son propre numéro", () => {
    expect(checkPassword("moi0812345678", { phone: "+243812345678" }))
      .toContain("Le mot de passe ne doit pas contenir votre numéro de téléphone.");
  });

  it("refuse son propre nom", () => {
    expect(checkPassword("Kabongo2026!", { fullName: "Grâce KABONGO" }))
      .toContain("Le mot de passe ne doit pas être votre nom.");
  });
});

describe("codes de secours", () => {
  it("8 codes différents, format XXXXX-XXXXX, sans caractère ambigu", () => {
    const codes = generateRecoveryCodes();
    expect(codes).toHaveLength(8);
    expect(new Set(codes).size).toBe(8);
    for (const c of codes) {
      expect(c).toMatch(/^[A-Z2-9]{5}-[A-Z2-9]{5}$/);
      expect(c).not.toMatch(/[01ILO]/);
    }
  });

  it("tolère minuscules, espaces et tirets à la saisie", () => {
    expect(normalizeRecoveryCode("abcde fghjk")).toBe("ABCDEFGHJK");
    expect(normalizeRecoveryCode("ABCDE-FGHJK")).toBe("ABCDEFGHJK");
    expect(normalizeRecoveryCode("ABCDE-FGHJ")).toBeNull();
    expect(normalizeRecoveryCode("ABCDE-FGHJ0")).toBeNull();
  });

  it("l'empreinte dépend du secret serveur (une base volée ne suffit pas)", () => {
    const a = hashRecoveryCode("ABCDE-FGHJK", SECRET)!;
    expect(a).toHaveLength(32);
    expect(hashRecoveryCode("abcde fghjk", SECRET)!.equals(a)).toBe(true);
    expect(hashRecoveryCode("ABCDE-FGHJK", SECRET + "x")!.equals(a)).toBe(false);
  });

  it("usages séparés : même valeur, empreintes différentes", () => {
    expect(hmac("appareil", "x", SECRET).equals(hmac("adresse", "x", SECRET))).toBe(false);
  });

  it("refuse un secret serveur absent ou trop court", () => {
    expect(() => hmac("appareil", "x", "court")).toThrow(/SP_HMAC_SECRET/);
  });

  it("format bytea pour la base", () => {
    expect(toBytea(Buffer.from([0, 255]))).toBe("\\x00ff");
  });

  it("alphabet de 31 signes", () => expect(RECOVERY_ALPHABET).toHaveLength(31));
});
