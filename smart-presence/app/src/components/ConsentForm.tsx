/**
 * Formulaire papier d'accord pour la photo (demi-feuille A4 = A5).
 * Signé par un parent ou le tuteur, gardé par l'école. Son nom est ensuite saisi dans la fiche de l'élève.
 */
export function ConsentForm({ school, year, student, klass }: {
  school: string; year: string; student?: string; klass?: string;
}) {
  const line = (v?: string) => v ? <strong>{v}</strong> : <span className="trait" />;
  return (
    <article className="accord">
      <header>
        <p className="accord-ecole">{school || <>École : <span className="trait long" /></>}</p>
        <h2>Accord pour la photo de l&apos;élève</h2>
      </header>
      <p className="accord-champs">Élève : {line(student)} &nbsp; Classe : {line(klass)} &nbsp; Année scolaire : <strong>{year}</strong></p>
      <p><strong>Pourquoi une photo ?</strong> Elle est imprimée sur la carte d&apos;élève. À l&apos;entrée, l&apos;agent compare
        la photo avec l&apos;élève : personne ne peut utiliser la carte d&apos;un autre.</p>
      <p><strong>L&apos;école s&apos;engage :</strong></p>
      <ul>
        <li>la photo sert <strong>seulement</strong> à la carte d&apos;élève et au contrôle des présences ;</li>
        <li>elle est gardée dans un espace protégé, visible seulement par le personnel autorisé de l&apos;école ;</li>
        <li>elle n&apos;est <strong>jamais publiée</strong> (affiche, réseaux sociaux, site internet) ni donnée à d&apos;autres ;</li>
        <li>vous pouvez <strong>retirer votre accord</strong> à tout moment auprès du secrétariat : la photo sera effacée ;</li>
        <li>sans accord, l&apos;élève reçoit quand même sa carte, <strong>sans photo</strong>.</li>
      </ul>
      <p className="accord-champs">Je soussigné(e) <span className="trait long" />,
        &nbsp;☐ père &nbsp;☐ mère &nbsp;☐ tuteur &nbsp;☐ autre : <span className="trait court" /></p>
      <p className="accord-choix">☐ <strong>J&apos;accepte</strong> que l&apos;école prenne et utilise la photo de mon enfant comme indiqué ci-dessus.</p>
      <p className="accord-choix">☐ <strong>Je refuse.</strong></p>
      <p className="accord-champs">Fait à <span className="trait" />, le <span className="trait court" /> &nbsp; Signature : <span className="trait" /></p>
      <footer>Réservé à l&apos;école — saisi dans SMART PRESENCE le <span className="trait court" /> par <span className="trait court" /></footer>
    </article>
  );
}
