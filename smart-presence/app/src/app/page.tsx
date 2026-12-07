export default function Accueil() {
  return (
    <div className="carte">
      <h1>La présence, en un scan.</h1>
      <p className="sous-titre">
        L&apos;élève présente sa carte, sa présence est notée dans le tableau de sa classe,
        et sa photo s&apos;affiche pour vérifier que c&apos;est bien lui.
      </p>
      <a className="bouton" href="/inscription">Créer mon école</a>
      <a className="bouton discret" href="/connexion">Se connecter</a>
    </div>
  );
}
