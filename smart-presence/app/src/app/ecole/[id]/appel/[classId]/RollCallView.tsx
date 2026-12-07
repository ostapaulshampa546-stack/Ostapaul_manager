"use client";
import { useCallback, useState } from "react";
import { closeRollCallAction, rollCallAction } from "@/app/actions/scan";
import { STATUS_LABEL, type DayRow } from "@/lib/attendance/table";
import type { RollCall } from "@/lib/scan/rollcall";
import { localTime } from "@/lib/scan/result";
import { classCode } from "@/lib/school/labels";
import { Scanner } from "../../scan/Scanner";

const name = (r: DayRow) => [r.last_name, r.post_name, r.first_name].filter(Boolean).join(" ");

/** L'appel d'une classe : la caméra en haut, la liste des élèves en bas, puis « Terminer l'appel » */
export function RollCallView({ initial }: { initial: RollCall }) {
  const [rc, setRc] = useState(initial);
  const [asking, setAsking] = useState(false);
  const [closing, setClosing] = useState(false);
  const [msg, setMsg] = useState<{ ok?: string; error?: string } | null>(null);
  const { school, klass } = rc;
  const code = classCode(klass);

  const refresh = useCallback(async () => {
    try { const r = await rollCallAction(school.id, klass.class_id); if (r) setRc(r); } catch { /* sans internet : la liste attendra */ }
  }, [school.id, klass.class_id]);

  const waiting = rc.rows.filter((r) => r.status === "pas_encore" || r.status === "absent");
  const here = rc.rows.filter((r) => r.status === "present" || r.status === "retard");

  const close = async () => {
    setClosing(true); setMsg(null);
    try {
      const r = await closeRollCallAction(school.id, klass.class_id);
      if (!r.ok) setMsg({ error: r.error });
      else { setMsg({ ok: `Appel terminé : ${r.absents} absent(s).` }); await refresh(); }
    } catch {
      setMsg({ error: "Pas d'internet : la fin de l'appel n'a pas été envoyée. Réessayez quand internet revient." });
    } finally { setClosing(false); setAsking(false); }
  };

  return (
    <>
      <Scanner school={school} call={{ classId: klass.class_id, code, closedAt: klass.closed_at }} onScanned={refresh} />
      <div className="appel">
        <div className="appel-compte">
          <strong>{here.length} / {rc.rows.length}</strong> scannés
          {klass.closed_at && <small>Appel terminé à {localTime(klass.closed_at, school.timezone)}</small>}
        </div>

        {msg?.ok && <p className="message ok" role="status">{msg.ok}</p>}
        {msg?.error && <p className="message erreur" role="alert">{msg.error}</p>}

        {!klass.closed_at && (asking ? (
          <div className="appel-confirmer" role="alertdialog" aria-label="Terminer l'appel">
            <p>{waiting.length === 0
              ? "Tous les élèves sont scannés."
              : `${waiting.length} élève(s) pas scanné(s) seront notés absents. Un élève scanné ensuite sera noté en retard.`}</p>
            <button className="bouton" onClick={close} disabled={closing}>{closing ? "Envoi…" : "Oui, terminer l'appel"}</button>
            <button className="bouton discret" onClick={() => setAsking(false)} disabled={closing}>Continuer à scanner</button>
          </div>
        ) : (
          <button className="bouton" onClick={() => setAsking(true)}>Terminer l&apos;appel</button>
        ))}

        <h2>{klass.closed_at ? "Absents" : "Pas encore scannés"} ({waiting.length})</h2>
        {waiting.length === 0
          ? <p className="aide">Personne.</p>
          : <ol className="appel-liste">{waiting.map((r) => (
              <li key={r.student_id} className={r.status}><span>{name(r)}</span><small>{r.matricule}</small></li>))}</ol>}

        <h2>Scannés ({here.length})</h2>
        {here.length > 0 && (
          <ol className="appel-liste">{here.map((r) => (
            <li key={r.student_id} className={r.status}>
              <span>{name(r)}</span>
              <small>{STATUS_LABEL[r.status]}{r.scanned_at ? ` · ${localTime(r.scanned_at, school.timezone)}` : ""}</small>
            </li>))}</ol>
        )}
        <div className="liens"><a href={`/ecole/${school.id}/appel`}>Autres classes</a></div>
      </div>
    </>
  );
}
