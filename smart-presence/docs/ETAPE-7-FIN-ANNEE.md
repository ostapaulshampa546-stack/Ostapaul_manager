# Étape 7 — Fin d'année

Cahier des charges : archiver les présences (lecture seule), faire expirer les cartes, créer la nouvelle année
et faire passer les élèves, recalculer puis figer les matricules. Réservé au propriétaire (mot de passe + double authentification).

## Choix de Paul (2026-12-07)
- **Préparation** : le secrétariat et la direction indiquent pour chaque élève « Passe » (par défaut), « Redouble » ou « Quitte l'école ».
- **Date** : clôture possible à partir du **2 juillet** (fin de l'année scolaire).
- **8e EB → 1re humanités** : l'élève passe, puis l'école le place dans une option après les inscriptions (« Élèves à placer »).
- **Enseignants** : l'école décide à la clôture s'ils gardent la classe du même nom.

## Écrans
- **Fin d'année** (tuile sur la page de l'école, direction et secrétariat) : résumé, classes à préparer,
  effectifs de l'an prochain (alerte si une classe dépasse l'effectif maximum), puis la clôture (propriétaire seul).
- **Une classe** : chaque élève avec trois boutons (Passe / Redouble / Quitte l'école) et sa classe l'an prochain. Enregistré tout de suite.
- **Clôture** : choix pour les enseignants, mot de passe, code à 6 chiffres, case « définitif ». Le serveur reconnecte le
  propriétaire avec ce mot de passe et ce code ; la base vérifie qu'ils datent de moins de 10 minutes.
- **Élèves à placer** : liste des élèves venus de 8e EB, choix de la classe de 1re humanités ; ils reçoivent le numéro suivant.
- Captures 43 à 45.

## Ce que fait la clôture (en une seule fois, tout ou rien)
1. L'année passe en « archivée » : présences et inscriptions en lecture seule.
2. Toutes les cartes de l'année expirent (le scan répond « Carte expirée »).
3. La nouvelle année est créée (1er septembre → 2 juillet) avec les mêmes classes ; les élèves passent :
   6e primaire → 7e EB, 8e EB → à placer, 4e humanités → fin des études (« termine »), redoublants dans la même classe,
   départs notés « parti ». La même section est gardée (6PA → 7EA).
4. Les matricules de la nouvelle année sont recalculés (ordre alphabétique) puis figés. L'ancien matricule reste dans l'historique.
- La direction et le secrétariat sont prévenus : « Imprimez les nouvelles cartes ».
- Refusée si une classe de l'an prochain dépasserait l'effectif maximum (message avec le nom de la classe).

## Base de données
- Migration `20261207000016_year_end.sql` : tables `year_end_decisions`, `pending_placements` (non lisibles depuis le navigateur),
  fonctions `set_year_end_decision`, `year_end_class`, `year_end_overview`, `close_school_year`, `list_pending_placements`,
  `place_pending_student`. Statut d'élève « termine » ajouté.
- Tests : `supabase/tests/99_year_end.sql` (413 tests en tout, tous réussis). Vérifié aussi sur « presence-qr-prototype » (annulé ensuite).

## Pas encore fait
- Consulter les tableaux d'une année archivée (lecture) depuis l'application : à prévoir.
