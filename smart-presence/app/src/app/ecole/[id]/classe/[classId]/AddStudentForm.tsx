"use client";
import { useActionState, useEffect, useRef } from "react";
import { addStudentAction, type StudentFormState } from "../../../../actions/students";
import { FormError } from "@/components/Field";

/** Saisie rapide : après chaque inscription, le formulaire se vide et revient sur « Nom ». */
export function AddStudentForm({ schoolId, classId }: { schoolId: string; classId: string }) {
  const [state, action, pending] = useActionState<StudentFormState, FormData>(addStudentAction, {});
  const form = useRef<HTMLFormElement>(null);
  useEffect(() => {
    if (state.ok) { form.current?.reset(); form.current?.querySelector<HTMLInputElement>("#lastName")?.focus(); }
  }, [state]);
  const v = state.error ? state.values : undefined;
  return (
    <form ref={form} action={action} className="saisie">
      <h2>Inscrire un élève</h2>
      <input type="hidden" name="school" value={schoolId} />
      <input type="hidden" name="class" value={classId} />
      <label htmlFor="lastName">Nom</label>
      <input id="lastName" type="text" name="lastName" required maxLength={60} autoCapitalize="characters" defaultValue={v?.lastName} placeholder="Ex. : TSHIBANDA" />
      <label htmlFor="postName">Postnom</label>
      <input id="postName" type="text" name="postName" maxLength={60} autoCapitalize="characters" defaultValue={v?.postName} placeholder="Ex. : KALALA" />
      <label htmlFor="firstName">Prénom</label>
      <input id="firstName" type="text" name="firstName" maxLength={60} autoCapitalize="words" defaultValue={v?.firstName} placeholder="Ex. : Jean-Paul" />
      {state.homonym && (
        <label className="case"><input type="checkbox" name="homonym" value="oui" /> C&apos;est un autre élève (même nom)</label>
      )}
      <FormError error={state.error} />
      {state.ok && <p className="message ok" role="status">{state.ok}</p>}
      <button className="bouton" disabled={pending}>{pending ? "Inscription…" : "Inscrire"}</button>
    </form>
  );
}
