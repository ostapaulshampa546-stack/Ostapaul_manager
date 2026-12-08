"use client";
import { useActionState, useState } from "react";
import { regenerateCodesAction, type FormState } from "../actions/auth";
import { FormError } from "@/components/Field";
import { RecoveryCodes } from "@/components/RecoveryCodes";

export function NewCodes() {
  const [state, action, pending] = useActionState<FormState>(regenerateCodesAction, {});
  const [confirm, setConfirm] = useState(false);
  if (state.codes) return <RecoveryCodes codes={state.codes} next="/accueil" nextLabel="Terminé" />;
  if (!confirm) {
    return <button type="button" className="bouton discret" onClick={() => setConfirm(true)}>Nouveaux codes de secours</button>;
  }
  return (
    <form action={action}>
      <p className="message attention">Vos anciens codes ne marcheront plus. Continuer ?</p>
      <FormError error={state.error} />
      <button className="bouton secondaire" disabled={pending}>{pending ? "Génération…" : "Oui, générer 8 nouveaux codes"}</button>
    </form>
  );
}
