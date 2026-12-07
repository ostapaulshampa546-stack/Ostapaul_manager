import { classCode, type ClassLike } from "@/lib/school/labels";
import { blockers, frenchDate, type Overview } from "@/lib/yearend/plan";
import { CloseYearForm } from "./CloseYearForm";

type Props = { id: string; schoolName: string; role: string | null; classes: (ClassLike & { id: string; students: number })[]; o: Overview };

/** Fin d'année : préparation (secrétariat, direction) et clôture (propriétaire) */
export function YearEndView({ id, schoolName, role, classes, o }: Props) {
  const stop = blockers(o);
  return (
    <div className="carte large">
      <p className="fil"><a href={`/ecole/${id}`}>{schoolName}</a> › Fin d&apos;année</p>
      <h1>Fin d&apos;année {o.year}</h1>
      <p className="sous-titre">Par défaut, chaque élève passe dans la classe suivante. Indiquez seulement les redoublants
        et les élèves qui quittent l&apos;école, classe par classe.</p>

      <div className="resume">
        <span className="st present">{o.passe} passent</span>
        <span className="st pas_encore">{o.redouble} redoublent</span>
        <span className="st absent">{o.quitte} quittent l&apos;école</span>
        {o.a_placer > 0 && <span className="st pas_encore">{o.a_placer} en 1re humanités (à placer)</span>}
        {o.termine > 0 && <span className="st present">{o.termine} terminent les humanités</span>}
      </div>

      <section className="groupe">
        <h2>1. Préparer chaque classe</h2>
        <ul className="fin-classes">
          {classes.map((c) => (
            <li key={c.id}><a href={`/ecole/${id}/fin-annee/${c.id}`}><strong>{classCode(c)}</strong><span>{c.students} élève(s)</span></a></li>
          ))}
        </ul>
      </section>

      <section className="groupe">
        <h2>2. Les classes en {o.next_year}</h2>
        {o.classes.length === 0 ? <p className="aide">Aucun élève pour l&apos;instant.</p> : (
          <ul className="fin-effectifs">
            {o.classes.map((c) => (
              <li key={c.code} className={c.over ? "trop" : ""}><strong>{c.code}</strong>
                <span>{c.students} / {c.capacity}{c.over ? " — trop d'élèves" : ""}</span></li>
            ))}
          </ul>
        )}
        <p className="aide">Les élèves de 8e EB passent en 1re humanités : après la clôture, vous les placez dans une option
          (« Élèves à placer »). Les élèves de 4e humanités terminent leurs études.</p>
      </section>

      <section className="groupe">
        <h2>3. Clôturer l&apos;année</h2>
        {stop.length > 0 && <ul className="message attention">{stop.map((s) => <li key={s}>{s}</li>)}</ul>}
        {role !== "proprietaire"
          ? <p className="aide">Seul le propriétaire clôture l&apos;année, avec son mot de passe et sa double authentification
              {o.possible ? "." : `, à partir du ${frenchDate(o.possible_from)}.`}</p>
          : stop.length === 0 && <CloseYearForm schoolId={id} year={o.year} nextYear={o.next_year} />}
      </section>
      <div className="liens"><a href={`/ecole/${id}`}>Retour à l&apos;école</a></div>
    </div>
  );
}
