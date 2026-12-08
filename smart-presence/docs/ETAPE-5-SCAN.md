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

# Étape 5b — Sans internet

Installée dans « presence-qr-prototype » (base vide). Pas encore en ligne.
Fichiers : `supabase/migrations/20261207000011_offline_scan.sql`, `app/src/lib/scan/offline.ts`, `app/src/lib/scan/storage.ts`,
`app/public/sw.js`, `app/src/components/SignOutButton.tsx`.
Tests : 322 vérifications dans la base + 89 tests du code serveur, tous réussis. Essai complet avec une caméra simulée et
internet coupé : lecture du QR, nom affiché, file d'attente, 2e passage, page rouverte sans internet.

## Sur le téléphone
- **Liste de l'école** : téléchargée à l'ouverture de l'écran de scan, puis toutes les 30 minutes. Elle contient
  l'empreinte de chaque carte valide, le nom, la classe et le matricule. **Pas de photo.** Avertissement si elle a plus de 24 h.
- **Page de scan gardée** : on peut la rouvrir sans internet (après une première ouverture avec internet).
- À la **déconnexion**, la liste, la file et la page gardée sont effacées. S'il reste des scans non envoyés,
  le téléphone prévient avant.

## Sans internet
- Le scan affiche **« À confirmer »** (gris) avec le nom, la classe et « Présent / En retard à 07:18 (heure du téléphone) ».
- Carte absente de la liste : « À confirmer », sans nom (vérifiée à l'envoi).
- Le même élève repasse : « Déjà scanné ». Bandeau : « Sans internet — 12 scan(s) à envoyer ».
- Si internet est faible (le service ne répond pas), le scan est aussi gardé sur le téléphone.

## Au retour d'internet
- Envoi automatique, 200 scans à la fois, toutes les 20 secondes tant qu'il en reste.
- **L'heure du téléphone est corrigée** : on mesure l'écart entre son horloge et celle du serveur au moment de l'envoi.
- La base revérifie tout : une carte annulée **avant** le scan donne « carte annulée » ; un scan fait **avant**
  l'annulation reste valable. Le premier passage du jour compte (même s'il est envoyé après un scan en ligne).
- **Signalements** en jaune : cartes annulées (avec le nom et le motif : « récupérez la carte »), expirées, inconnues.
- Un scan renvoyé deux fois (coupure pendant l'envoi) n'est compté qu'une fois.
- Refusés : scans de plus de 3 jours, heure dans le futur.
- Le téléphone envoie le **code** de la carte, pas seulement l'empreinte : un agent ne peut pas marquer présent un élève
  dont il n'a pas eu la carte en main.

## Limites
- Liste : 30 téléchargements par heure et par personne (inscrits au journal). Envoi : 3 000 scans par heure.
- Si la session expire sur le serveur (sans passer par « Se déconnecter »), la liste reste sur le téléphone jusqu'à
  la prochaine déconnexion ou son remplacement.

## Pour l'audit de sécurité
- Vider de temps en temps les reçus d'envoi (`private.offline_scan_receipts`).
- Essai sur un vrai téléphone Android (caméra, lampe, détecteur de QR) dès la première mise en ligne privée.

---

# Étape 5c — Appel en classe

Remarque de Paul : le contrôle peut se faire en classe, quand tous les élèves sont assis, par la personne chargée de l'appel.

## Ce que fait l'école
- **Réglages → Contrôle des présences** : « À l'entrée de l'école » (comme avant) ou « En classe (appel) ».
  Seuls le propriétaire et les administrateurs changent ce choix ; il est inscrit au journal.

## L'appel
- Bouton **« Faire l'appel »** sur la page de l'école (et de la classe) : liste des classes que la personne peut appeler,
  avec « 7 / 10 scannés » et « Appel terminé à 07:42 ». L'enseignant voit **seulement ses classes**.
- La page d'appel : la caméra en haut, la liste en dessous (« Pas encore scannés » puis « Scannés »), mise à jour après chaque scan.
- **Scanné = Présent** (quelle que soit l'heure).
- **« Terminer l'appel »** (avec confirmation) : les élèves non scannés deviennent **Absents**. Une seule fois par jour et par classe.
- **Scanné après la fin de l'appel = Présent** : l'élève n'est plus absent ; son heure d'arrivée reste visible.
- Pendant l'appel d'une classe, une carte d'**une autre classe** est refusée (« Élève d'une autre classe (6PB) ») et rien n'est noté.
- Sans internet : la liste de la **classe** est gardée sur le téléphone (comme 5b) ; les scans sont « À confirmer » puis envoyés.
  « Terminer l'appel » demande internet.
- Tant que l'appel n'est pas terminé, les élèves non scannés restent « Pas encore arrivé » ; l'enseignant peut écrire
  un motif dès la fin de l'appel.

## Base de données
- `schools.scan_mode` (`entree` / `classe`), `set_scan_mode`.
- Table `roll_calls` (classe, jour, heure de fin, auteur) ; `close_roll_call`, `roll_call_classes`.
- `scan_card`, `scan_roster`, `sync_offline_scans` reçoivent la classe de l'appel (facultative).
- Tests : `supabase/tests/98_roll_call.sql` (375 tests en tout, tous réussis).

---

# Plus de « retard » (décision de Paul, 2026-12-07)
- Seulement deux statuts : **Présent** et **Absent**. L'heure d'arrivée reste dans le tableau, le PDF et l'Excel.
- Le **motif** s'écrit seulement pour une **absence**.
- Réglage « Heure de retard » → **« Heure de début des cours »** : à l'entrée, un élève non scanné est absent 2 h après.
- Base : migration `20261207000015_no_late.sql` ; la base refuse désormais le statut « retard ».
