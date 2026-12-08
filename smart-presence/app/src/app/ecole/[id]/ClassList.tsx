"use client";
import { useActionState } from "react";
import { deleteClassAction, type SchoolFormState } from "../../actions/school";
import { CYCLES, classCode, classLabel, type Cycle } from "@/lib/school/labels";
import { FormError } from "@/components/Field";

type Row = { id: string; cycle: Cycle; level: number; section: string; option_code: string | null; capacity: number; students: number };

function DeleteButton({ schoolId, row }: { schoolId: string; row: Row }) {
  const [state, action, pending] = useActionState<SchoolFormState, FormData>(deleteClassAction, {});
  return (
    <form action={action} onSubmit={(e) => { if (!confirm(`Supprimer la classe ${classLabel(row)} ?`)) e.preventDefault(); }}>
      <input type="hidden" name="school" value={schoolId} />
      <input type="hidden" name="class" value={row.id} />
      <button className="mini" disabled={pending} aria-label={`Supprimer ${classLabel(row)}`}>Supprimer</button>
      <FormError error={state.error} />
    </form>
  );
}

export function ClassList({ schoolId, classes, canManage }: { schoolId: string; classes: Row[]; canManage: boolean }) {
  return (
    <>
      {CYCLES.map((cy) => {
        const rows = classes.filter((c) => c.cycle === cy.value);
        if (rows.length === 0) return null;
        return (
          <section className="groupe" key={cy.value}>
            <h2>{cy.label}</h2>
            {rows.map((r) => (
              <div className="classe" key={r.id}>
                <div>
                  <strong><a href={`/ecole/${schoolId}/classe/${r.id}`}>{classLabel(r)}</a></strong>
                  <small>{classCode(r)} · {r.students} / {r.capacity} élèves</small>
                </div>
                {canManage && r.students === 0 && <DeleteButton schoolId={schoolId} row={r} />}
              </div>
            ))}
          </section>
        );
      })}
    </>
  );
}
