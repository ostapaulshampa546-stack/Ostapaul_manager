"use client";
import { useActionState } from "react";
import { updateSettingsAction, type SchoolFormState } from "../../../actions/school";
import { FormError } from "@/components/Field";

export function SettingsForm({ school }: { school: { id: string; name: string; late_time: string; max_class_size: number; timezone: string; scan_mode: "entree" | "classe" } }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(updateSettingsAction, {});
  return (
    <form className="carte" action={action}>
      <p className="fil"><a href={`/ecole/${school.id}`}>{school.name}</a> › Réglages</p>
      <h1>Réglages de l&apos;école</h1>
      <input type="hidden" name="school" value={school.id} />
      <label htmlFor="name">Nom de l&apos;école</label>
      <input id="name" name="name" type="text" required maxLength={120} defaultValue={school.name} />
      <fieldset>
        <legend>Contrôle des présences</legend>
        <input type="hidden" name="scanModeBefore" value={school.scan_mode} />
        <div className="choix large">
          <label><input type="radio" name="scanMode" value="entree" defaultChecked={school.scan_mode === "entree"} />
            <span>À l&apos;entrée de l&apos;école<small>Scanné à l&apos;entrée = présent ; non scanné = absent 2 h après le début des cours.</small></span></label>
          <label><input type="radio" name="scanMode" value="classe" defaultChecked={school.scan_mode === "classe"} />
            <span>En classe (appel)<small>Quand les élèves sont assis : scanné avant la fin de l&apos;appel = présent,
              non scanné = absent ; scanné après l&apos;appel = présent. L&apos;enseignant fait l&apos;appel de ses classes.</small></span></label>
        </div>
      </fieldset>
      <label htmlFor="lateTime">Heure de début des cours</label>
      <input id="lateTime" name="lateTime" type="time" required defaultValue={school.late_time.slice(0, 5)} />
      <p className="aide">Contrôle à l&apos;entrée : un élève non scanné est noté absent 2 h après cette heure.</p>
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
