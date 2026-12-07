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
