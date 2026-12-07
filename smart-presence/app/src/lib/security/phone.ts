/**
 * Numéros de téléphone (RDC). Même règle que private.normalize_phone dans la base.
 * Formats acceptés : 0812345678 · 812345678 · 243812345678 · 00243 812 345 678 · +243-81-234-5678
 */
export function normalizePhone(input: string): string | null {
  const d = input.replace(/[\s().-]/g, "");
  if (/^\+243\d{9}$/.test(d)) return d;
  if (/^00243\d{9}$/.test(d)) return "+" + d.slice(2);
  if (/^243\d{9}$/.test(d)) return "+" + d;
  if (/^0\d{9}$/.test(d)) return "+243" + d.slice(1);
  if (/^\d{9}$/.test(d)) return "+243" + d;
  return null;
}

/** Affichage lisible : +243 81 234 5678 */
export function formatPhone(phone: string): string {
  const p = normalizePhone(phone);
  if (!p) return phone;
  return `+243 ${p.slice(4, 6)} ${p.slice(6, 9)} ${p.slice(9)}`;
}

/**
 * Identifiant interne caché, dérivé du numéro, utilisé seulement pour le
 * service de connexion (qui exige une adresse). Jamais montré, jamais utilisé
 * pour envoyer un message : la confirmation par e-mail est désactivée et les
 * comptes sont créés par le serveur.
 * Le domaine ".invalid" est réservé (RFC 2606) : aucun message ne peut y partir.
 * À vérifier à l'étape 3b sur le vrai service ; sinon, prendre un sous-domaine
 * appartenant à OSTAPAUL MANAGER, sans boîte aux lettres.
 */
export const LOGIN_EMAIL_DOMAIN = "telephone.smartpresence.invalid";

export function loginIdForPhone(phone: string): string {
  const p = normalizePhone(phone);
  if (!p) throw new Error("Numéro invalide : format +243 suivi de 9 chiffres");
  return `${p.slice(1)}@${LOGIN_EMAIL_DOMAIN}`;
}
