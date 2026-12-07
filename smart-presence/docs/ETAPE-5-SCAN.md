# Étape 5a — Le scan des cartes à l'entrée (en ligne)

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000010_scan.sql`, `app/src/lib/scan/`, `app/src/app/actions/scan.ts`,
`app/src/app/ecole/[id]/scan/`.
Tests : 302 vérifications dans la base + 83 tests du code serveur, tous réussis. Lecture d'un vrai QR par une caméra
simulée vérifiée.

## Qui
Agent de scan, secrétariat, administrateurs, propriétaire (avec double authentification). Pas les enseignants.

## L'écran
- Bouton « Scanner les cartes » sur la page de l'école. Plein écran, caméra arrière, lampe si le téléphone en a une.
- Lecture du QR par le détecteur du téléphone (Android récent) ou, sinon, par jsQR (tous les navigateurs).
- Résultat en grand, avec son et vibration, puis retour automatique à la caméra (ou toucher l'écran) :

| Résultat | Couleur | Ce que voit l'agent |
|---|---|---|
| Présent | vert | photo, nom, classe, matricule, heure |
| En retard | orange | idem |
| Déjà enregistré | bleu | heure du premier passage |
| Carte expirée | rouge | « envoyez l'élève au secrétariat » |
| Carte annulée | rouge | motif (perdue, volée…) : « gardez-la » |
| Carte inconnue | rouge | aucun nom |

- Compteur du jour en haut : élèves arrivés / élèves de l'école.
- Photo : remise seulement juste après un scan reconnu, jamais gardée. Option « Montrer la photo » (environ 50 Ko
  par élève : on peut l'enlever pour économiser les données).

## Règles
- Heure du **serveur** (pas celle du téléphone), dans le fuseau de l'école (Kinshasa ou Lubumbashi).
- Retard à partir de l'heure de retard + 1 minute : 07:30:59 = présent, 07:31 = retard.
- Le premier passage du jour compte. Un élève marqué absent puis arrivé devient « en retard ».
- Une carte d'une autre école donne « carte inconnue » (on ne dit rien de plus).
- Chaque tentative est notée (contrôle), sans jamais garder le code de la carte.
- 120 scans par minute au plus par personne.

## Pour l'audit de sécurité
- Revoir les droits d'exécution des fonctions du schéma `private` (elles ne sont pas publiées par l'API ;
  `private.record_scan` est déjà fermé).

# Étape 5b — Sans internet (à faire)
Liste de l'école sur le téléphone (nom, classe, empreinte des cartes), scans gardés et affichés « À confirmer »,
envoi au retour d'internet avec contrôle de l'heure du téléphone.
