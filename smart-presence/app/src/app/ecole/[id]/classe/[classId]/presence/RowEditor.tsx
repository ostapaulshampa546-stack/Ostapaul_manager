"use client";
import { useActionState, useState } from "react";
import { setAttendanceAction, setReasonAction, type AttendanceFormState } from "@/app/actions/attendance";
import type { DayStatus } from "@/lib/attendance/table";

type Props = {
  ids: { school: string; klass: string; student: string; day: string };
  status: DayStatus; time: string; reason: string | null; lateTime: string;
  rights: { correct: boolean; reason: boolean };
};

function Hidden({ ids }: { ids: Props["ids"] }) {
  return (<>
    <input type="hidden" name="school" value={ids.school} /><input type="hidden" name="class" value={ids.klass} />
    <input type="hidden" name="student" value={ids.student} /><input type="hidden" name="day" value={ids.day} />
  </>);
}

/** Corrections d'une ligne : motif (enseignant, secrétariat, direction) ; statut (secrétariat, direction) */
export function RowEditor({ ids, status, time, reason, lateTime, rights }: Props) {
  const [r1, reasonAction, p1] = useActionState<AttendanceFormState, FormData>(setReasonAction, {});
  const [r2, statusAction, p2] = useActionState<AttendanceFormState, FormData>(setAttendanceAction, {});
  const [choice, setChoice] = useState<string>(status === "pas_encore" ? "present" : status);
  const now = new Date().toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
  const needsTime = choice === "present" || choice === "retard";

  return (
    <div className="ligne-edition">
      {rights.reason && status !== "present" && status !== "pas_encore" && (
        <form action={reasonAction}>
          <Hidden ids={ids} />
          <label className="champ">
            <span>Motif {status === "retard" ? "du retard" : "de l'absence"}</span>
            <input type="text" name="reason" defaultValue={reason ?? ""} maxLength={200} placeholder="Ex. : malade (mot des parents)" />
          </label>
          {r1.error && <p className="message erreur" role="alert">{r1.error}</p>}
          {r1.ok && <p className="message ok">{r1.ok}</p>}
          <button className="bouton secondaire" disabled={p1}>Enregistrer le motif</button>
        </form>
      )}
      {rights.correct && (
        <form action={statusAction}>
          <Hidden ids={ids} />
          <fieldset>
            <legend>Corriger</legend>
            <div className="choix-statut">
              {[["present", "Présent"], ["retard", "En retard"], ["absent", "Absent"], ["automatique", "Annuler la correction"]].map(([v, l]) => (
                <label key={v}><input type="radio" name="status" value={v} checked={choice === v} onChange={() => setChoice(v!)} /> {l}</label>
              ))}
            </div>
          </fieldset>
          {needsTime && (
            <label className="champ"><span>Heure d&apos;arrivée (retard après {lateTime})</span>
              <input type="time" name="time" defaultValue={time || now} required /></label>
          )}
          {choice !== "automatique" && (
            <label className="champ"><span>Motif (facultatif)</span>
              <input type="text" name="reason" defaultValue={reason ?? ""} maxLength={200} placeholder="Ex. : carte oubliée" /></label>
          )}
          {r2.error && <p className="message erreur" role="alert">{r2.error}</p>}
          {r2.ok && <p className="message ok">{r2.ok}</p>}
          <button className="bouton" disabled={p2}>Enregistrer</button>
        </form>
      )}
    </div>
  );
}
