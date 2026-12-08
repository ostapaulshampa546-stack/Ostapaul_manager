"use client";
import { useActionState, useState } from "react";
import {
  consentAction, deleteStudentAction, moveStudentAction, setLeftAction, type StudentFormState,
  updateNamesAction, withdrawConsentAction,
} from "../../../../actions/students";
import { FormError } from "@/components/Field";
import { PhotoCapture } from "./PhotoCapture";

type Student = { id: string; classId: string; lastName: string; postName: string; firstName: string;
  active: boolean; consent: boolean; hasPhoto: boolean };
type Action = (s: StudentFormState, f: FormData) => Promise<StudentFormState>;

function Result({ state }: { state: StudentFormState }) {
  return (<><FormError error={state.error} />{state.ok && <p className="message ok" role="status">{state.ok}</p>}</>);
}

function Hidden({ schoolId, student }: { schoolId: string; student: Student }) {
  return (<><input type="hidden" name="school" value={schoolId} /><input type="hidden" name="student" value={student.id} />
    <input type="hidden" name="class" value={student.classId} /></>);
}

/** Action sensible : un premier appui explique, un second confirme. */
function Confirmed({ schoolId, student, action, label, explain, confirmLabel, extra }: {
  schoolId: string; student: Student; action: Action; label: string; explain: string; confirmLabel: string;
  extra?: Record<string, string>;
}) {
  const [state, run, pending] = useActionState<StudentFormState, FormData>(action, {});
  const [open, setOpen] = useState(false);
  return (
    <form action={run} onSubmit={() => setOpen(false)}>
      <Hidden schoolId={schoolId} student={student} />
      {Object.entries(extra ?? {}).map(([k, v]) => <input key={k} type="hidden" name={k} value={v} />)}
      {!open
        ? <button type="button" className="bouton secondaire" onClick={() => setOpen(true)}>{label}</button>
        : (
          <div className="confirmation">
            <p>{explain}</p>
            <button className="bouton danger" disabled={pending}>{pending ? "Un instant…" : confirmLabel}</button>
            <button type="button" className="bouton discret" onClick={() => setOpen(false)}>Annuler</button>
          </div>
        )}
      <Result state={state} />
    </form>
  );
}

export function StudentActions({ schoolId, student, classes, frozen }: {
  schoolId: string; student: Student; classes: { id: string; label: string }[]; frozen: boolean;
}) {
  const [names, namesRun, namesPending] = useActionState<StudentFormState, FormData>(updateNamesAction, {});
  const [move, moveRun, movePending] = useActionState<StudentFormState, FormData>(moveStudentAction, {});
  const [consent, consentRun, consentPending] = useActionState<StudentFormState, FormData>(consentAction, {});

  return (
    <>
      {student.active && (
        <section className="groupe">
          <h2>Photo</h2>
          {student.consent
            ? (
              <>
                <PhotoCapture schoolId={schoolId} studentId={student.id} hasPhoto={student.hasPhoto} />
                <Confirmed schoolId={schoolId} student={student} action={withdrawConsentAction} label="Les parents retirent leur accord"
                  explain="La photo sera effacée et ne pourra plus être prise sans un nouvel accord signé."
                  confirmLabel="Retirer l'accord et effacer la photo" />
              </>
            )
            : (
              <form action={consentRun}>
                <Hidden schoolId={schoolId} student={student} />
                <p className="message info">Avant la photo, il faut l&apos;accord écrit d&apos;un parent ou du tuteur
                  (formulaire signé, gardé par l&apos;école). <a href={`/ecole/${schoolId}/formulaire-accord`}>Formulaire à imprimer</a></p>
                <label htmlFor="givenBy">Nom du parent ou du tuteur qui a signé</label>
                <input id="givenBy" type="text" name="givenBy" required maxLength={120} placeholder="Ex. : Mama Thérèse KALALA (mère)" />
                <label className="case"><input type="checkbox" name="signed" value="oui" /> Le formulaire d&apos;accord a été signé.</label>
                <Result state={consent} />
                <button className="bouton secondaire" disabled={consentPending}>{consentPending ? "Enregistrement…" : "Enregistrer l'accord"}</button>
              </form>
            )}
        </section>
      )}

      {student.active && (
        <section className="groupe">
          <h2>Corriger les noms</h2>
          <form action={namesRun}>
            <Hidden schoolId={schoolId} student={student} />
            <label htmlFor="lastName">Nom</label>
            <input id="lastName" type="text" name="lastName" required maxLength={60} defaultValue={student.lastName} />
            <label htmlFor="postName">Postnom</label>
            <input id="postName" type="text" name="postName" maxLength={60} defaultValue={student.postName} />
            <label htmlFor="firstName">Prénom</label>
            <input id="firstName" type="text" name="firstName" maxLength={60} defaultValue={student.firstName} />
            {frozen && <p className="aide">Les matricules sont figés : le matricule ne change pas.</p>}
            <Result state={names} />
            <button className="bouton secondaire" disabled={namesPending}>{namesPending ? "Enregistrement…" : "Enregistrer"}</button>
          </form>
        </section>
      )}

      {student.active && classes.length > 0 && (
        <section className="groupe">
          <h2>Changer de classe</h2>
          <form action={moveRun}>
            <input type="hidden" name="school" value={schoolId} /><input type="hidden" name="student" value={student.id} />
            <label htmlFor="newClass">Nouvelle classe</label>
            <select id="newClass" name="class" required defaultValue="">
              <option value="" disabled>Choisir…</option>
              {classes.map((c) => <option key={c.id} value={c.id}>{c.label}</option>)}
            </select>
            <p className="aide">{frozen ? "Matricules figés : l'élève garde son matricule."
              : "Il recevra un numéro dans la nouvelle classe."}</p>
            <Result state={move} />
            <button className="bouton secondaire" disabled={movePending}>{movePending ? "Changement…" : "Changer de classe"}</button>
          </form>
        </section>
      )}

      <section className="groupe">
        <h2>Départ</h2>
        {student.active
          ? <Confirmed schoolId={schoolId} student={student} action={setLeftAction} extra={{ left: "oui" }} label="A quitté l'école"
              explain="Sa carte ne marchera plus. Son historique de présences est gardé." confirmLabel="Enregistrer le départ" />
          : <Confirmed schoolId={schoolId} student={student} action={setLeftAction} extra={{ left: "non" }} label="Est revenu à l'école"
              explain="Il retrouve sa classe et son matricule. Il faudra lui imprimer une nouvelle carte." confirmLabel="Enregistrer le retour" />}
        {!frozen && (
          <Confirmed schoolId={schoolId} student={student} action={deleteStudentAction} label="Supprimer (erreur de saisie)"
            explain="Seulement pour un élève inscrit par erreur, sans carte ni présence. Tout est effacé, photo comprise."
            confirmLabel="Supprimer définitivement" />
        )}
      </section>
    </>
  );
}
