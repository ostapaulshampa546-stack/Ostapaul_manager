"use client";
import { useActionState, useState } from "react";
import { createClassesAction, type SchoolFormState } from "../../../actions/school";
import { CYCLES, type Cycle } from "@/lib/school/labels";
import { FormError } from "@/components/Field";

const SECTIONS = ["A", "B", "C", "D", "E", "F", "G", "H"];

export function AddClassesForm({ schoolId, schoolName, options }:
  { schoolId: string; schoolName: string; options: { id: string; code: string; name: string }[] }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(createClassesAction, {});
  const [cycle, setCycle] = useState<Cycle>("P");
  const levels = CYCLES.find((c) => c.value === cycle)!.levels;
  return (
    <form className="carte" action={action}>
      <p className="fil"><a href={`/ecole/${schoolId}`}>{schoolName}</a> › Classes</p>
      <h1>Ajouter des classes</h1>
      <p className="sous-titre">Choisissez le niveau, puis cochez les sections : plusieurs classes sont créées d&apos;un coup.</p>
      <input type="hidden" name="school" value={schoolId} />

      <fieldset>
        <legend>Cycle</legend>
        <div className="choix">
          {CYCLES.map((c) => (
            <label key={c.value}>
              <input type="radio" name="cycle" value={c.value} checked={cycle === c.value} onChange={() => setCycle(c.value)} />
              <span>{c.label}</span>
            </label>
          ))}
        </div>
      </fieldset>

      <fieldset key={cycle}>
        <legend>Niveau</legend>
        <div className="choix">
          {levels.map((l, i) => (
            <label key={l}><input type="radio" name="level" value={l} defaultChecked={i === 0} />
              <span>{l === 1 ? "1re" : `${l}e`}</span></label>
          ))}
        </div>
      </fieldset>

      {cycle === "H" && (
        options.length === 0
          ? <p className="message attention">Ajoutez d&apos;abord une option des humanités (ex. PED, SCI). <a href={`/ecole/${schoolId}/options`}>Ajouter une option</a></p>
          : <>
              <label htmlFor="option">Option</label>
              <select id="option" name="option" required>
                {options.map((o) => <option key={o.id} value={o.id}>{o.code} — {o.name}</option>)}
              </select>
            </>
      )}

      <fieldset>
        <legend>Sections</legend>
        <div className="choix">
          {SECTIONS.map((s, i) => (
            <label key={s}><input type="checkbox" name="section" value={s} defaultChecked={i === 0} /><span>{s}</span></label>
          ))}
        </div>
        <label htmlFor="otherSections" style={{ fontWeight: 600 }}>Autres sections (facultatif)</label>
        <input id="otherSections" name="otherSections" type="text" placeholder="Ex. : I, J, K" />
      </fieldset>

      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
      <button className="bouton" disabled={pending}>{pending ? "Création…" : "Créer les classes"}</button>
      <div className="liens"><a href={`/ecole/${schoolId}`}>Retour à l&apos;école</a></div>
    </form>
  );
}
