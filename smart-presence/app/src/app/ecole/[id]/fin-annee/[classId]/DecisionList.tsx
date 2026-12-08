"use client";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { setDecisionAction } from "@/app/actions/yearend";
import { DECISIONS, exceptions, type Decision, type YearEndRow } from "@/lib/yearend/plan";

const name = (r: YearEndRow) => [r.last_name, r.post_name, r.first_name].filter(Boolean).join(" ");

export function DecisionList({ schoolId, classId, rows }: { schoolId: string; classId: string; rows: YearEndRow[] }) {
  const router = useRouter();
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const choose = async (r: YearEndRow, d: Decision) => {
    if (d === r.decision) return;
    setBusy(r.student_id); setError(null);
    try {
      const res = await setDecisionAction(schoolId, classId, r.student_id, d);
      if (res.error) setError(`${name(r)} : ${res.error}`); else router.refresh();
    } catch { setError("Pas d'internet : le choix n'a pas été enregistré."); }
    finally { setBusy(null); }
  };

  if (rows.length === 0) return <p className="message info">Aucun élève dans cette classe.</p>;
  return (
    <>
      <p className="aide">{rows.length} élève(s) · {exceptions(rows)} redoublant(s) ou départ(s)</p>
      {error && <p className="message erreur" role="alert">{error}</p>}
      <ol className="fin-eleves">
        {rows.map((r) => (
          <li key={r.student_id} className={r.decision}>
            <div><strong>{name(r)}</strong><small>{r.matricule} → <b>{r.next_class}</b></small></div>
            <div className="fin-choix" role="radiogroup" aria-label={`Fin d'année : ${name(r)}`}>
              {DECISIONS.map((d) => (
                <button key={d.value} type="button" role="radio" aria-checked={r.decision === d.value}
                        className={r.decision === d.value ? "choisi" : ""} disabled={busy === r.student_id}
                        onClick={() => choose(r, d.value)}>{d.label}</button>
              ))}
            </div>
          </li>
        ))}
      </ol>
    </>
  );
}
