"use client";
import { useActionState } from "react";
import { updateSettingsAction, type SchoolFormState } from "../../../actions/school";
import { FormError } from "@/components/Field";

export function SettingsForm({ school }: { school: { id: string; name: string; late_time: string; max_class_size: number; timezone: string } }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(updateSettingsAction, {});
  return (
    <form className="carte" action={action}>
      <p className="fil"><a href={`/ecole/${school.id}`}>{school.name}</a> › Réglages</p>
      <h1>Réglages de l&apos;école</h1>
      <input type="hidden" name="school" value={school.id} />
      <label htmlFor="name">Nom de l&apos;école</label>
      <input id="name" name="name" type="text" required maxLength={120} defaultValue={school.name} />
      <label htmlFor="lateTime">Heure de retard</label>
      <input id="lateTime" name="lateTime" type="time" required defaultValue={school.late_time.slice(0, 5)} />
      <p className="aide">Un élève scanné après cette heure est noté « Retard ».</p>
      <label htmlFor="maxClassSize">Effectif maximum par classe</label>
      <input id="maxClassSize" name="maxClassSize" type="number" min={1} max={200} required defaultValue={school.max_class_size} />
      <fieldset>
        <legend>Heure de référence</legend>
        <div className="choix">
          <label><input type="radio" name="timezone" value="Africa/Kinshasa" defaultChecked={school.timezone === "Africa/Kinshasa"} /><span>Kinshasa (ouest)</span></label>
          <label><input type="radio" name="timezone" value="Africa/Lubumbashi" defaultChecked={school.timezone === "Africa/Lubumbashi"} /><span>Lubumbashi (est)</span></label>
        </div>
      </fieldset>
      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
      <button className="bouton" disabled={pending}>{pending ? "Enregistrement…" : "Enregistrer"}</button>
      <div className="liens"><a href={`/ecole/${school.id}`}>Retour à l&apos;école</a></div>
    </form>
  );
}
