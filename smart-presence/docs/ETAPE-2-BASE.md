# Étape 2 — La base de données (en français simple)

Fichier technique : `supabase/migrations/20261206000001_schema.sql`
Tests (données fictives) : `supabase/tests/run.sh` — 47 vérifications réussies.

## Nom de la base (proposition)
Choix de Paul : projet Supabase **`presence-qr-prototype`** (identifiant unique : `tdovgvvxfbjpjezufros`).
Structure installée le 2026-12-06, base vide, vérifiée sur Postgres 17.

## Ce que la base contient

| Table | Rôle |
|---|---|
| profiles | Utilisateurs : numéro +243 (unique), nom. Aucun e-mail. |
| schools | Écoles et réglages : heure de retard (07:30 par défaut), effectif maximum (60), fuseau (Kinshasa ou Lubumbashi). |
| school_members | Qui travaille dans quelle école, avec quel rôle. |
| school_years | Années scolaires (2026-2027), date de fin, archivage, gel des matricules. |
| humanities_options | Options des humanités, liste libre de chaque école (ex. PED). |
| classes | Classes d'une année : cycle, niveau, option, section, effectif. |
| class_teachers | Enseignants rattachés à leurs classes. |
| students | Élèves. Leur identifiant interne caché ne change jamais. |
| enrollments | L'élève dans une classe pour une année : rang et matricule. |
| cards | Cartes : seul le haché du code QR est gardé, date d'expiration, révocation. |
| attendance | Présences : une ligne par élève et par jour (Date, Heure, Statut, Motif). |
| scan_events | Toutes les tentatives de scan, même les cartes inconnues (contrôle et limites). |
| audit_log | Journal des actions sensibles. Impossible à modifier ou effacer. |

## Les matricules
- Primaire : `4PB-014/26-27` (4e, Primaire, section B, rang 14, année 2026-2027)
- Éducation de base : `7EB-006/26-27` (7e, cycle E, section B)
- Humanités : `2H-PED-A-021/26-27` (2e, Humanités, option PED, section A)
- Recalcul par classe, ordre alphabétique nom → postnom → prénom (accents et majuscules ignorés), puis gel.
- Après le gel, un matricule ne change plus. Un nouvel élève reçoit le numéro suivant de sa classe.
- Changement de classe pendant l'année : l'élève garde son matricule, et son numéro n'est jamais redonné.
- Nouvelle année : nouveau matricule (ex. `4PB-005/26-27` devient `5PB-001/27-28`). L'ancien reste dans l'historique ; l'identifiant interne ne change pas.

## Qui voit quoi (lecture seulement depuis le navigateur)

| | Propriétaire | Administrateur | Secrétariat | Enseignant | Agent de scan |
|---|---|---|---|---|---|
| Classes, élèves, présences | toute l'école | toute l'école | toute l'école | ses classes | rien |
| Cartes (sans le code) | oui | oui | oui | non | non |
| Journal | oui | oui | non | non | non |

Aucune écriture directe : ajouter un élève, émettre une carte ou scanner passera par des fonctions serveur contrôlées (étapes suivantes).

## Protections vérifiées par les tests
Isolation entre écoles ; aucune écriture depuis le navigateur ; code QR jamais lisible ;
effectif maximum ; photo seulement avec accord enregistré ; journal intouchable ;
année archivée en lecture seule ; carte perdue révoquée immédiatement.
