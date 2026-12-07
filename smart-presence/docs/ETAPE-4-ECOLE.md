# Étape 4a — Créer son école et ses classes (en français simple)

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000005_school_setup.sql`, `app/src/app/ecole/`.
Tests : 141 vérifications dans la base + 49 tests du code serveur, tous réussis.

## Ce que l'on peut faire
1. **Créer son école** (depuis « Mon compte ») : nom, année scolaire, fuseau horaire.
   - Il faut avoir activé la double authentification.
   - Le créateur devient **propriétaire**.
   - L'année va par défaut du **1er septembre au 2 juillet** (modifiable).
   - 3 écoles au plus par personne (au-delà : contacter SMART PRESENCE).
2. **Réglages** : nom, heure de retard (07:30 par défaut), effectif maximum (60 par défaut), fuseau
   (Kinshasa ou Lubumbashi). Chaque changement est inscrit au journal avec l'avant et l'après.
3. **Options des humanités** : liste libre, vide au départ (ex. PED — Pédagogie générale).
   Une option désactivée ne permet plus de créer de nouvelles classes.
4. **Classes** : on choisit le cycle, le niveau (et l'option pour les humanités), puis on coche
   les sections : plusieurs classes sont créées d'un coup. Une classe déjà existante n'est pas doublée.
   - Effectif propre à une classe possible (jamais en dessous du nombre d'élèves déjà inscrits).
   - Suppression possible seulement si la classe est vide.

## Qui peut faire quoi
- Propriétaire et administrateurs (avec double authentification) : tout ce qui précède.
- Secrétariat, enseignants, agents de scan : voient les classes, ne modifient rien.
- Une autre école ne voit et ne modifie rien.

## Correction technique
- La politique de sécurité des pages bloquait l'interactivité en mode développement seulement ;
  corrigé sans affaiblir la version réelle (vérifié : la version réelle n'autorise pas `eval`).

---

# Étape 4b — L'équipe de l'école

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000006_team.sql`, `app/src/lib/team/`, `app/src/app/ecole/[id]/equipe/`,
`app/src/app/premiere-connexion/`. Tests : 186 vérifications dans la base + 64 tests du code serveur, tous réussis.

## Ajouter une personne (choix 1 validé par Paul)
1. L'administrateur tape le **nom**, le **numéro** et choisit le **rôle**.
2. Un **mot de passe provisoire de 12 chiffres** s'affiche **une seule fois** (ex. `4821 0937 5521`),
   à remettre en main propre ou à dicter. Il marche **72 heures**.
3. À sa première connexion, la personne doit choisir **son propre mot de passe** (même l'administrateur
   ne le connaîtra pas), puis reçoit ses **8 codes de secours**. Propriétaire et administrateur passent
   ensuite à la double authentification (obligatoire).
4. Tant que le mot de passe provisoire n'est pas changé, la base ne lui donne **aucun droit**.

## Qui gère qui
| Personne connectée | Peut ajouter, changer de rôle, retirer l'accès, réinitialiser |
|---|---|
| Propriétaire | administrateurs, secrétariat, enseignants, agents de scan |
| Administrateur | secrétariat, enseignants, agents de scan |
| Autres rôles | personne |

Personne ne se gère soi-même. Le propriétaire n'est géré que par SMART PRESENCE (niveau 3).
La base vérifie ces règles elle-même, quel que soit l'écran.

## Fiche d'un membre
- **Changer le rôle.** Un enseignant qui change de rôle perd ses classes.
- **Classes d'un enseignant** : il ne verra que ces classes.
- **Mot de passe oublié (niveau 1)** : nouveau mot de passe provisoire, ses appareils sont déconnectés,
  la personne et les administrateurs sont prévenus, inscrit au journal.
- **Téléphone perdu** : retrait de la double authentification, appareils déconnectés, prévenu, journal.
- **Retirer l'accès** : la personne ne voit plus rien de l'école ; compte et historique gardés ; réversible.
- Toute action sensible demande une **confirmation** (deux appuis).

## Changement par rapport à l'étape 3
- Un administrateur ne peut plus réinitialiser le mot de passe du propriétaire ni d'un autre administrateur
  (seulement ceux qu'il gère). Le propriétaire oublié passe par son code de secours (niveau 2) ou SMART PRESENCE (niveau 3).

## Limites
- 30 comptes créés par heure et par école au plus.
- Un numéro qui a déjà un compte SMART PRESENCE ne peut pas encore être ajouté (question pour Paul :
  enseignant qui travaille dans deux écoles).

---

# Étape 4c — Les élèves et leurs photos

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000007_students.sql`, `app/src/lib/students/`,
`app/src/app/ecole/[id]/classe/`, `app/src/app/ecole/[id]/eleve/`, `app/src/app/photo/`.
Tests : 227 vérifications dans la base + 68 tests du code serveur, tous réussis.

## Inscrire les élèves
- Depuis la page d'une classe : Nom, Postnom, Prénom, puis « Inscrire ». Le formulaire se vide aussitôt
  pour l'élève suivant (saisie rapide).
- Nom et postnom écrits en MAJUSCULES, prénom avec majuscule initiale (« jean-paul » → « Jean-Paul »).
- Même nom déjà inscrit dans l'école → la base demande de confirmer « C'est un autre élève ».
- Qui : propriétaire, administrateurs, secrétariat. Les enseignants voient seulement leurs classes ;
  l'agent de scan ne voit pas la liste.

## Matricules
1. Pendant les inscriptions : numéros **provisoires**, dans l'ordre d'arrivée.
2. « Refaire l'ordre alphabétique » (propriétaire ou administrateur) : classement par nom, postnom, prénom,
   sans tenir compte des accents (ÉBÉDI est classé comme EBEDI).
3. « Figer les matricules » (**propriétaire seul**, avec confirmation) : dernier classement puis gel pour l'année.
   Ensuite : un nouvel élève prend le numéro suivant de sa classe ; un élève qui change de classe garde
   son matricule ; plus aucune suppression.

## Fiche d'un élève
- Corriger les noms, changer de classe, « A quitté l'école » (sa carte est révoquée aussitôt, l'historique est gardé),
  « Est revenu ». « Supprimer » seulement pour une erreur de saisie, avant le gel, sans carte ni présence.

## Photos (données sensibles d'enfants)
- **Aucune photo sans accord** : on enregistre le nom du parent ou du tuteur qui a signé le formulaire papier
  (gardé par l'école), la date et la personne qui l'a saisi. Inscrit au journal.
- Prise avec le téléphone : la photo est recadrée (portrait) et réduite à **450 × 600** sur le téléphone avant
  l'envoi (environ 50 Ko : économise les données mobiles). Aucune position GPS ne reste dans le fichier.
- Le serveur revérifie : vraie photo JPEG, taille et dimensions raisonnables.
- Rangées dans un **espace privé** : aucun lien public. Chaque photo est remise par notre serveur, une par une,
  seulement à une personne qui a le droit de voir l'élève, et n'est jamais gardée en cache.
- Les parents retirent leur accord → la photo est **effacée**.
- Une nouvelle photo remplace l'ancienne, qui est effacée.

## Formulaire d'accord photo (papier)
- Page « Formulaires d'accord photo » d'une classe : un formulaire prérempli (nom, classe, année) pour chaque élève
  sans accord, deux par feuille A4. Page « formulaire vierge » de l'école aussi.
- Le parent coche « J'accepte » ou « Je refuse », signe ; l'école garde le papier et saisit le nom du parent.

## Pour l'audit de sécurité
- Revérifier sur le vrai service qu'aucune règle d'accès ne permet de lire l'espace « photos-eleves » (vérifié : aucune).

---

# Étape 4d — Impression des cartes

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000008_cards.sql`, `app/src/lib/cards/qr.ts`, `app/src/components/CardFaces.tsx`,
`app/src/app/ecole/[id]/classe/[classId]/cartes/`, `app/src/app/actions/cards.ts`.
Tests : 246 vérifications dans la base + 71 tests du code serveur, tous réussis.

## Imprimer
- Page d'une classe → « Imprimer les cartes » : « élèves sans carte » (le plus courant) ou « toute la classe » (réimpression).
- Deux façons : **feuille A4** (10 cartes, recto puis verso aligné pour l'impression recto-verso, à découper et plastifier)
  ou **imprimante à cartes PVC** (une face par page au format CR80).
- Seulement **après le gel des matricules** (le matricule est imprimé sur la carte).
- Recto : école, photo (ou silhouette sans accord), noms, classe, année, matricule. Verso : QR code + « Valable pour l'année scolaire ».

## Sécurité
- Chaque carte = un jeton aléatoire de 256 bits. Le serveur le transforme en QR code ; le jeton n'est jamais renvoyé
  tel quel au navigateur et la base n'en garde que l'empreinte. **Imprimez aussitôt** : on ne peut pas réafficher une carte.
- Réimprimer la carte d'un élève (perdue, abîmée, volée) annule aussitôt l'ancienne. Inscrit au journal avec le motif.
- « Annuler la carte » sur la fiche de l'élève : la carte ne marche plus, sans en imprimer une nouvelle.
- Les cartes expirent à la fin de l'année scolaire. Un élève parti n'a plus de carte.
- Au plus 200 cartes par impression et 2 000 par heure et par école.

---

# Étape 4e — Une personne dans deux écoles

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000009_join_invites.sql`, `app/src/components/InviteButtons.tsx`.
Tests : 273 vérifications dans la base + 73 tests du code serveur, tous réussis.

- « Ajouter une personne » avec un numéro qui a **déjà un compte** → pas de nouveau compte : une **invitation** est envoyée.
- La personne la voit sur sa page « Mon compte » : « L'école X vous invite comme Enseignant » → **Accepter** ou **Refuser**.
  Tant qu'elle n'a pas accepté, elle n'a aucun accès. Elle garde son mot de passe et sa double authentification.
- Valable 7 jours. L'école voit les « Invitations en attente » dans son équipe et peut les annuler.
- Le propriétaire et les administrateurs de l'école sont prévenus de la réponse. Tout est inscrit au journal.
- Un rôle par école : on peut être enseignant dans une école et secrétariat dans l'autre.
- Sécurité : une école ne peut pas réinitialiser le mot de passe ni la double authentification d'une personne qui
  travaille aussi dans une autre école (il faut ses codes de secours, ou SMART PRESENCE).
