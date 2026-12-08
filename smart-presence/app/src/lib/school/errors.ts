/** Traduit une erreur de la base en message simple pour l'écran. */
export function friendlyDbError(message: string | undefined | null): string {
  const m = message ?? "";
  if (/violates check constraint/i.test(m)) return "Valeur non acceptée. Vérifiez ce que vous avez saisi.";
  if (/duplicate key|already exists/i.test(m)) return "Cet élément existe déjà.";
  if (/permission denied|JWT|not authenticated/i.test(m)) return "Session expirée ou droits insuffisants. Reconnectez-vous.";
  // Nos propres messages (en français) sont montrés tels quels
  if (/^[A-ZÀ-Ý][^\n]{3,200}$/.test(m) && !/relation|column|function|syntax|Error|fetch|ECONN|timeout|network/i.test(m)) return m;
  return "Le service est momentanément indisponible. Réessayez dans quelques minutes.";
}
