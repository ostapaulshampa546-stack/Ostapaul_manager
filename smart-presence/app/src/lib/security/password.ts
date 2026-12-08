/**
 * Règles du mot de passe (vérifiées sur le serveur, jamais envoyées à la base) :
 *  - 10 caractères minimum, 128 maximum ;
 *  - pas un mot de passe courant (même avec des chiffres ou des signes autour) ;
 *  - pas une suite (1234567890, azertyuiop) ni un caractère répété ;
 *  - ne contient pas son propre numéro ni son nom.
 * Messages en français simple, pour l'écran.
 */

export const PASSWORD_MIN = 10;
export const PASSWORD_MAX = 128;

// Mots courants (comparés sans accents, sans majuscules, sans chiffres ni signes autour)
const COMMON_WORDS = new Set([
  "password", "motdepasse", "motdepass", "passe", "passer", "secret", "admin", "administrateur",
  "azerty", "azertyuiop", "qwerty", "qwertyuiop", "abcdef", "abcdefgh", "abcdefghij",
  "bonjour", "bonsoir", "salut", "merci", "soleil", "amour", "jetaime", "iloveyou", "loveyou",
  "princesse", "prince", "chocolat", "football", "foot", "bienvenue", "welcome", "letmein",
  "dieu", "dieuestbon", "jesus", "jesuschrist", "jesusestseigneur", "emmanuel", "christ",
  "alleluia", "hallelujah", "amen", "gloire", "seigneur", "eternel", "grace", "benediction",
  "congo", "rdc", "rdcongo", "kinshasa", "kin", "lubumbashi", "goma", "bukavu", "kisangani",
  "matadi", "kananga", "mbujimayi", "kolwezi", "likasi", "tshikapa", "bunia", "kindu",
  "mazembe", "tpmazembe", "vita", "vitaclub", "leopards", "lingala", "swahili", "tshiluba",
  "ecole", "ecolier", "eleve", "professeur", "directeur", "prefet", "college", "lycee",
  "institut", "complexe", "scolaire", "smartpresence", "presence", "ostapaul", "manager",
  "maman", "papa", "mama", "famille", "enfant", "bebe", "cherie", "cheri", "mamour",
  "orange", "airtel", "vodacom", "africell", "mpesa", "samsung", "iphone", "android",
  "telephone", "ordinateur", "internet", "google", "facebook", "whatsapp", "monkey", "dragon",
  "master", "superman", "batman", "shadow", "sunshine", "freedom", "victoire", "liberte",
  "test", "essai", "utilisateur", "user", "login", "connexion",
]);

const KEYBOARD_ROWS = [
  "azertyuiop", "qsdfghjklm", "wxcvbn", "qwertyuiop", "asdfghjkl", "zxcvbnm",
  "abcdefghijklmnopqrstuvwxyz", "01234567890", "09876543210",
];

function fold(s: string): string {
  return s.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
}

function isSequenceOrRepeat(pw: string): boolean {
  const s = fold(pw);
  if (/^(.)\1+$/.test(s)) return true;                    // aaaaaaaaaa
  if (/^(.{1,3})\1+$/.test(s)) return true;               // ababababab, 123123123123
  for (const row of KEYBOARD_ROWS) {
    const rev = [...row].reverse().join("");
    if (row.includes(s) || rev.includes(s)) return true;  // 1234567890, azertyuiop
  }
  return false;
}

export type PasswordContext = { phone?: string | null; fullName?: string | null };

export function checkPassword(pw: string, ctx: PasswordContext = {}): string[] {
  const errors: string[] = [];
  if ([...pw].length < PASSWORD_MIN) errors.push(`Au moins ${PASSWORD_MIN} caractères.`);
  if ([...pw].length > PASSWORD_MAX) errors.push(`Au plus ${PASSWORD_MAX} caractères.`);

  const folded = fold(pw);
  const core = folded.replace(/^[^a-z]+|[^a-z]+$/g, "");   // sans chiffres ni signes autour
  const lettersOnly = folded.replace(/[^a-z]/g, "");
  if (COMMON_WORDS.has(folded) || COMMON_WORDS.has(core) || COMMON_WORDS.has(lettersOnly)) {
    errors.push("Ce mot de passe est trop courant. Choisissez une phrase à vous, par exemple trois mots.");
  } else if (isSequenceOrRepeat(pw)) {
    errors.push("Pas de suite (1234…, azerty…) ni de caractère répété.");
  }

  const digits = pw.replace(/\D/g, "");
  const phoneDigits = (ctx.phone ?? "").replace(/\D/g, "").slice(-9);
  if (phoneDigits.length === 9 && digits.includes(phoneDigits)) {
    errors.push("Le mot de passe ne doit pas contenir votre numéro de téléphone.");
  }
  for (const part of fold(ctx.fullName ?? "").split(/[^a-z]+/)) {
    if (part.length >= 4 && lettersOnly.includes(part) && lettersOnly.length - part.length < 6) {
      errors.push("Le mot de passe ne doit pas être votre nom.");
      break;
    }
  }
  return errors;
}
