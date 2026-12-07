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
