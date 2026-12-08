"use client";
import { useActionState } from "react";
import { placeStudentAction, type YearEndState } from "@/app/actions/yearend";

export function PlaceForm({ schoolId, pendingId, targets }: { schoolId: string; pendingId: string; targets: { id: string; code: string }[] }) {
  const [state, action, pending] = useActionState<YearEndState, FormData>(placeStudentAction, {});
  if (state.ok) return <p className="message ok">{state.ok}</p>;
  return (
    <form action={action} className="placer">
      <input type="hidden" name="school" value={schoolId} />
      <input type="hidden" name="pending" value={pendingId} />
      <select name="class" required defaultValue="" aria-label="Classe de 1re humanités" disabled={targets.length === 0}>
        <option value="" disabled>Classe…</option>
        {targets.map((t) => <option key={t.id} value={t.id}>{t.code}</option>)}
      </select>
      <button className="bouton secondaire" disabled={pending || targets.length === 0}>{pending ? "…" : "Placer"}</button>
      {state.error && <p className="message erreur" role="alert">{state.error}</p>}
    </form>
  );
}
