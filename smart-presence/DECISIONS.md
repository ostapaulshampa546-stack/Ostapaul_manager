# SMART PRESENCE — Décisions validées

Projet séparé d'OSTAPAUL MANAGER (dossier `smart-presence/`, base Supabase dédiée).

| Sujet | Décision | Date |
|---|---|---|
| Architecture | Projet séparé, sa propre base Supabase | 2026-12-06 |
| Heure de début des cours (ancienne « heure de retard ») | 07:30 par défaut, modifiable par chaque école | 2026-12-06 |
| Colonnes du tableau | N°, Nom, Postnom, Prénom, Date, Heure, Statut, Motif | 2026-12-06 |
| Carte | Validée (étape 1), bandeau « CARTE D'ÉLÈVE » gardé, pas de logo pour l'instant | 2026-12-06 |
| Base de données | Projet Supabase « presence-qr-prototype » (réf. tdovgvvxfbjpjezufros) | 2026-12-06 |
| Matricule 7EB | 7e, cycle E (éducation de base), section B : correct | 2026-12-06 |
| Changement de classe | Pendant l'année, l'élève garde son matricule ; son numéro n'est pas redonné | 2026-12-06 |
| Nouvelle année | Nouveau matricule à chaque année (nouvelle classe + rang alphabétique), puis figé ; l'ancien reste dans l'historique | 2026-12-06 |
| Fiche élève | Ni sexe ni date de naissance | 2026-12-07 |
| Comptes (3a) | Validés : règles du mot de passe, 8 codes de secours, 3 niveaux de réinitialisation, contestation pendant 48 h | 2026-12-07 |
| Double authentification perdue | Retirée seulement par un autre administrateur (niveau 1) ou par SMART PRESENCE (niveau 3), jamais par un code de secours | 2026-12-07 |
| Limites | 5 erreurs / 15 min par numéro ; 30 / 15 min par adresse ; 3 inscriptions / h par appareil ; 20 / h par adresse | 2026-12-07 |
| Anti-robot | Cloudflare Turnstile (gratuit) | 2026-12-07 |
| Arrivée dans l'équipe | L'administrateur crée le compte (numéro, nom, rôle) ; mot de passe provisoire affiché une fois, à changer à la première connexion | 2026-12-07 |
| Hors connexion | Oui : scans gardés sur le téléphone, affichés « À confirmer » jusqu'à l'envoi ; cartes révoquées signalées à l'envoi | 2026-12-06 |
| Qui scanne | Agent de scan, secrétariat, administrateurs, propriétaire ; pas les enseignants | 2026-12-07 |
| Retard | **Supprimé** (décision de Paul) : seulement Présent / Absent ; l'heure d'arrivée reste visible ; « heure de retard » devient « heure de début des cours » | 2026-12-07 |
| Scan hors connexion | Le téléphone garde nom + classe + empreinte des cartes (pas de photo), effacés à la déconnexion | 2026-12-07 |
| Corrections du tableau | Secrétariat et direction corrigent ; l'enseignant écrit le motif seulement | 2026-12-07 |
| Motif | Seulement pour une absence | 2026-12-07 |
| Fin d'année : préparation | Secrétariat et direction : passe (par défaut), redouble, quitte l'école | 2026-12-07 |
| Fin d'année : date | Clôture à partir du 2 juillet ; propriétaire, mot de passe + code de moins de 10 minutes | 2026-12-07 |
| 8e EB → 1re humanités | L'élève passe, puis l'école le place dans une option après les inscriptions | 2026-12-07 |
| Enseignants à la nouvelle année | Au choix de l'école, à la clôture (garder la classe du même nom ou non) | 2026-12-07 |
| Validations groupées (« oui à tout ») | 4d cartes, 4e invitation 7 jours, 5a photo par défaut et durée d'affichage, 5b 30 min / 24 h / 3 jours, 5c pas de fin d'appel automatique, 6 jours sans classe (samedi, dimanche, congés) et récapitulatifs semaine / mois / élève, options des humanités en liste libre | 2026-12-07 |
| Absent | Non scanné : à l'entrée, absent 2 h après le début des cours ; en classe, absent à la fin de l'appel ; jours passés : absent | 2026-12-07 |
| Délai de correction | 7 jours, ensuite propriétaire et administrateurs seulement | 2026-12-07 |
| Deux écoles | Une personne peut être dans deux écoles ; elle accepte l'invitation elle-même | 2026-12-07 |
| Lieu du contrôle | Au choix de l'école : à l'entrée ou en classe (appel : scanné = présent, non scanné à la fin de l'appel = absent, scanné après = présent) | 2026-12-07 |
| Qui fait l'appel en classe | L'enseignant (ses classes seulement), l'agent de scan, le secrétariat, la direction | 2026-12-07 |

## Encore à confirmer avec Paul
- Deuxième appel l'après-midi (étape 5c)
- Prix : par élève ou par école
- Impression des cartes : à la charge de l'école ou des élèves (réponse de Paul, 2026-12-07) ; SMART PRESENCE ne gère pas ce paiement

## Étape 1 — Identité visuelle (validée le 2026-12-06)
- `design/icone.svg` : icône (aperçu : `design/apercu-icone.png`)
- `design/maquette-carte.html` : carte CR80 recto/verso, données fictives (aperçu : `design/apercu-carte.png`)
- Couleurs : bleu ciel `#9AD8F5` (bandeaux), bleu ciel icône `#7CCBF2`, bleu foncé `#0B3A6E` (texte), rose pâle `#FCE4EC` (fond), rose coche `#F2709C`, blanc.

## Étape 2 — Base de données (validée le 2026-12-06)
Voir `docs/ETAPE-2-BASE.md`. Structure installée dans « presence-qr-prototype », vide, aucune donnée.

## Étape 3a — Comptes et sécurité (validée le 2026-12-07)
Voir `docs/ETAPE-3-COMPTES.md`. Installée dans « presence-qr-prototype », base vide.

## Étape 3b — Écrans d'inscription et de connexion (validée le 2026-12-07)
Application dans `app/`, captures dans `design/ecrans/`. Pas encore en ligne.


## Étape 4a — École, réglages, options, classes (validée le 2026-12-07)
Voir `docs/ETAPE-4-ECOLE.md`. Installée dans « presence-qr-prototype », base vide. Captures 10 à 13 dans `design/ecrans/`.

## Étape 4b — Équipe de l'école (validée le 2026-12-07)
Voir `docs/ETAPE-4-ECOLE.md` (partie 4b). Installée dans « presence-qr-prototype », base vide. Captures 14 à 18.
Validé : mot de passe provisoire de 12 chiffres valable 72 h ; qui gère qui ; textes d'aide des rôles.
Réglé ensuite (étape 4e) : une personne peut travailler dans deux écoles, par invitation qu'elle accepte.

## Étape 4c — Élèves et photos (validée le 2026-12-07)
Voir `docs/ETAPE-4-ECOLE.md` (partie 4c). Installée dans « presence-qr-prototype », base vide. Captures 19 à 22.
Validé : nom et postnom en MAJUSCULES ; gel des matricules par le propriétaire seul ;
accord photo = nom du parent + formulaire papier signé gardé par l'école (`design/formulaire-accord-photo.pdf`) ; photo 450 × 600.

## Étape 4d — Impression des cartes (validée le 2026-12-07)
Voir `docs/ETAPE-4-ECOLE.md` (partie 4d). Installée dans « presence-qr-prototype », base vide. Capture 23,
exemple `design/exemple-planche-cartes-A4.pdf` (données fictives).
Propositions à valider : deux façons d'imprimer (feuille A4 de 10 cartes à découper et plastifier, ou imprimante
à cartes PVC) ; cartes seulement après le gel des matricules ; sans accord photo, une silhouette remplace la photo ;
réimprimer une carte annule aussitôt l'ancienne.

## Étape 4e — Une personne dans deux écoles (validée le 2026-12-07)
Voir `docs/ETAPE-4-ECOLE.md` (partie 4e). Installée dans « presence-qr-prototype », base vide. Captures 24 à 26.
Validé par Paul : un enseignant peut être dans deux écoles ; la personne doit accepter l'invitation elle-même.
Proposé : invitation valable 7 jours ; l'école peut l'annuler ; une école ne peut pas réinitialiser le mot de passe
ni la double authentification d'une personne qui travaille aussi ailleurs (règle déjà en place).

## Étape 5a — Scan en ligne (validée le 2026-12-07)
Voir `docs/ETAPE-5-SCAN.md`. Installée dans « presence-qr-prototype », base vide. Captures 27 à 32.
Proposé : 1er passage du jour retenu ; écran plein (vert, orange, bleu, rouge) avec son et vibration ;
photo affichée pour comparer (option, environ 50 Ko par élève) ; 120 scans par minute au plus par personne.

## Étape 5b — Scan sans internet (validée le 2026-12-07)
Voir `docs/ETAPE-5-SCAN.md` (partie 5b). Installée dans « presence-qr-prototype », base vide. Captures 33 à 35.
Proposé : liste de l'école renouvelée toutes les 30 min (avertissement après 24 h) ; envoi automatique ;
heure du téléphone corrigée ; scans de plus de 3 jours refusés ; signalements à l'envoi.

## Étape 6 — Tableaux de présence et exports (validée le 2026-12-07)
Voir `docs/ETAPE-6-TABLEAUX.md`. Installée dans « presence-qr-prototype », base vide. Captures 36 à 38,
exemples `design/exemple-tableau-presence.pdf` et `.xlsx`.
Proposé : PDF par « Imprimer → Enregistrer en PDF » ; vue « Présences du jour » pour toute l'école ; visa de la direction sur la feuille.
À décider : jours sans classe (week-ends, congés) ; récapitulatifs par semaine / mois / élève.

## Étape 5c — Appel en classe (validée le 2026-12-07)
Voir `docs/ETAPE-5-SCAN.md` (partie 5c). Installée dans « presence-qr-prototype », base vide. Captures 39 à 42.
Proposé : réglage dans « Réglages » (propriétaire et administrateurs) ; pendant l'appel d'une classe, une carte d'une autre
classe est refusée et rien n'est noté ; « Terminer l'appel » une fois par jour et par classe, après confirmation ;
l'appel marche sans internet (liste de la classe sur le téléphone), mais « Terminer l'appel » demande internet.
À décider : si l'appel est oublié, faut-il le terminer tout seul à une heure fixe (proposition : non, la classe reste
« pas encore arrivé » et la direction corrige) ; un deuxième appel l'après-midi.

## Étape 7 — Fin d'année (validée le 2026-12-07)
Voir `docs/ETAPE-7-FIN-ANNEE.md`. Installée dans « presence-qr-prototype », base vide. Captures 43 à 45.
À faire ensuite : récapitulatifs semaine / mois / élève et jours sans classe (validés, pas encore construits) ;
consulter une année archivée.

## Étape 8 — Site vitrine (validée le 2026-12-07)
Voir `docs/ETAPE-8-VITRINE.md`. Rien n'est en ligne. Captures 46 à 49.
Proposé : carte 3D en CSS (pas de bibliothèque 3D), image fixe sur téléphone lent ; aucun prix ni témoignage affiché.
À décider : coordonnées en bas de page (nom OSTAPAUL MANAGER, numéro WhatsApp, ville ?).

## Étape 9 — Audit de sécurité (en attente de validation)
Voir `docs/ETAPE-9-SECURITE.md`. Corrections installées dans « presence-qr-prototype » (base vide). Rien n'est en ligne.
À décider : mise à jour de Next.js 16 plus tard ; date de la première mise en ligne privée pour l'essai Android.
