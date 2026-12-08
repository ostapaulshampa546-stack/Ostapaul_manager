import type { CardSheet } from "@/app/actions/cards";
import { FloatingCard } from "@/components/vitrine/FloatingCard";
import { qrPath } from "@/lib/cards/qr";

export const metadata = {
  title: "SMART PRESENCE — La présence des élèves, en un scan",
  description: "Cartes d'élèves à QR code, scan au téléphone même sans internet, tableaux de présence PDF et Excel.",
};

// Carte de démonstration : élève fictif, QR fictif (refusé par le scan : « carte inconnue »)
const DEMO: CardSheet = {
  school: "Complexe scolaire Exemple", year: "2026-2027", classLabel: "7e EB A",
  cards: [{ studentId: "demo", lastName: "KABONGO", postName: "MUKENDI", firstName: "Grâce", matricule: "7EB-006/26-27",
            hasPhoto: false, qr: qrPath("DEMO-SMART-PRESENCE-CARTE-FICTIVE-NONVALIDE") }],
};

const STEPS = [
  { t: "Votre numéro de téléphone", d: "Format +243. Pas d'e-mail, pas de code SMS : l'inscription est immédiate." },
  { t: "Mot de passe et codes de secours", d: "10 caractères au moins. Vous recevez 8 codes de secours à garder sur papier." },
  { t: "Créer l'école", d: "Nom, heure de début des cours, contrôle à l'entrée ou en classe (appel)." },
  { t: "Créer les classes", d: "Primaire, éducation de base, humanités par option, avec leurs sections." },
  { t: "Ajouter les élèves avec photo", d: "Nom, postnom, prénom. La photo seulement avec l'accord des parents." },
  { t: "Imprimer les cartes et scanner", d: "Cartes au format bancaire. Le téléphone scanne, même sans internet." },
];

export default function Vitrine() {
  return (
    <div className="vitrine">
      <section className="vitrine-haut">
        <div className="vitrine-texte">
          <h1>La présence des élèves, en un scan.</h1>
          <p>Chaque élève a sa carte à QR code. Un scan au téléphone, et sa présence est notée dans le tableau de sa classe.</p>
          <div className="vitrine-actions">
            <a className="bouton" href="/inscription">Créer mon école</a>
            <a className="bouton discret" href="/connexion">Se connecter</a>
          </div>
        </div>
        <FloatingCard sheet={DEMO} />
      </section>

      <ul className="vitrine-atouts">
        <li><strong>Sans internet</strong><span>Les scans sont gardés sur le téléphone et envoyés au retour du réseau.</span></li>
        <li><strong>Photo à l&apos;écran</strong><span>L&apos;agent voit la photo : la carte d&apos;un autre ne passe pas.</span></li>
        <li><strong>Tableaux prêts</strong><span>Présents, absents et motifs, par classe et par jour, en PDF et Excel.</span></li>
      </ul>

      <section className="vitrine-parcours">
        <h2>Votre école prête en 6 étapes</h2>
        <ol>
          {STEPS.map((s, i) => (
            <li key={s.t}><span className="vitrine-num" aria-hidden="true">{i + 1}</span>
              <div><strong>{s.t}</strong><p>{s.d}</p></div></li>
          ))}
        </ol>
        <a className="bouton" href="/inscription">Créer mon école</a>
      </section>

      <footer className="vitrine-pied">SMART PRESENCE · Données de chaque école séparées et protégées · Photos d&apos;élèves avec accord des parents</footer>
    </div>
  );
}
