"use client";
import { useActionState } from "react";
import { saveOptionAction, type SchoolFormState } from "../../../actions/school";
import { FormError } from "@/components/Field";

type Opt = { id: string; code: string; name: string; active: boolean };

/** Ajout d'une option, ou (compact) activation / désactivation d'une option existante. */
export function OptionForm({ schoolId, option, compact }: { schoolId: string; option?: Opt; compact?: boolean }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(saveOptionAction, {});
  if (compact && option) {
    return (
      <form action={action}>
        <input type="hidden" name="school" value={schoolId} />
        <input type="hidden" name="code" value={option.code} />
        <input type="hidden" name="name" value={option.name} />
        <input type="hidden" name="active" value={option.active ? "non" : "oui"} />
        <button className="mini" style={option.active ? undefined : { borderColor: "var(--vert)", color: "var(--vert)" }} disabled={pending}>
          {option.active ? "Désactiver" : "Réactiver"}
        </button>
        <FormError error={state.error} />
      </form>
    );
  }
  return (
    <form action={action}>
      <input type="hidden" name="school" value={schoolId} />
      <label htmlFor="code">Code (2 à 6 lettres)</label>
      <input id="code" name="code" type="text" required maxLength={6} placeholder="PED" style={{ textTransform: "uppercase" }} />
      <label htmlFor="optname">Nom de l&apos;option</label>
      <input id="optname" name="name" type="text" required maxLength={80} placeholder="Pédagogie générale" />
      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
      <button className="bouton" disabled={pending}>{pending ? "Enregistrement…" : "Ajouter l'option"}</button>
    </form>
  );
}
