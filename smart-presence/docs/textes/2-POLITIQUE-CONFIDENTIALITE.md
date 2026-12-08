# Politique de confidentialité — SMART PRESENCE

> **BROUILLON** à faire relire par un juriste en RDC (notamment au regard du Code du numérique de 2023 et des textes sur la protection des données personnelles). Les passages [À COMPLÉTER] attendent une décision de Paul.

Dernière mise à jour : [À COMPLÉTER : date]

## 1. Qui est responsable
- **L'école** décide quels élèves inscrire et comment utiliser les présences : elle est responsable des données de ses élèves.
- **OSTAPAUL MANAGER** ([À COMPLÉTER : adresse, contact]) fournit l'outil et traite ces données **pour le compte de l'école**, uniquement pour faire fonctionner le service.
- Pour les comptes du personnel (numéro, nom), OSTAPAUL MANAGER est responsable.

## 2. Quelles données, et pourquoi

| Données | Pour quoi faire |
|---|---|
| **Personnel de l'école** : numéro de téléphone, nom complet, rôle, mot de passe (jamais lisible : seule une empreinte chiffrée est gardée), codes de secours (empreinte chiffrée) | Se connecter, savoir qui a le droit de faire quoi |
| **Élèves** : nom, postnom, prénom, classe, matricule, année scolaire | Inscrire l'élève, imprimer sa carte, remplir les tableaux |
| **Photo de l'élève** (facultative) | Afficher la photo sur la carte et à l'écran de l'agent, pour éviter qu'un élève utilise la carte d'un autre. **Seulement avec l'accord écrit d'un parent ou tuteur et du directeur.** |
| **Présences** : jour, heure d'arrivée, présent ou absent, motif d'absence, qui a noté | Tenir les tableaux de présence de l'école |
| **Scans** : date, heure, résultat (carte valable, inconnue, annulée…), qui a scanné, appareil | Contrôler et empêcher la fraude |
| **Journal des actions** : qui a fait quoi et quand (ajout d'élève, changement de rôle, correction d'une présence…) | Sécurité, et pouvoir vérifier en cas de litige |
| **Sécurité de la connexion** : tentatives de connexion, identifiant anonyme de l'appareil (cookie), empreinte de l'adresse internet | Bloquer les tentatives de piratage |

Nous ne collectons **pas** : adresse des familles, téléphone des parents, date de naissance, notes scolaires, position GPS.
Nous ne faisons **pas** de publicité, nous ne vendons **pas** et ne louons **pas** les données.

## 3. Qui peut voir les données
- **Dans l'école**, selon le rôle :
  - propriétaire et administrateurs : toute l'école ;
  - secrétariat : élèves, cartes, présences ;
  - enseignant : seulement ses classes ;
  - agent de scan : le nom et la photo de l'élève au moment du scan.
- **Aucune autre école** ne peut voir ces données.
- **L'équipe SMART PRESENCE** n'y accède que pour résoudre un problème à la demande de l'école, ou pour la sécurité.
- **Nos prestataires techniques**, qui hébergent le service sans exploiter les données :
  - Supabase : base de données et stockage des photos, serveurs situés en [À COMPLÉTER : région choisie] ;
  - Vercel : affichage du site ;
  - Cloudflare Turnstile : protection contre les robots à l'inscription.
- Les autorités, seulement si la loi l'exige.

## 4. Comment les données sont protégées
- Connexion chiffrée (HTTPS) à chaque échange.
- Chaque école est séparée des autres par des règles d'accès dans la base de données.
- Les photos sont dans un espace privé. Elles ne sont jamais publiques et jamais gardées sur les téléphones.
- La double authentification est obligatoire pour la direction.
- Les tentatives de connexion sont limitées.
- Le journal des actions ne peut être ni modifié ni effacé.
- Sans internet, les scans sont gardés sur le téléphone de l'agent jusqu'à leur envoi, puis effacés du téléphone.

## 5. Combien de temps
| Données | Durée |
|---|---|
| Élèves, présences, scans | Pendant toute l'utilisation du service par l'école (les années passées restent consultables). Après l'arrêt : effacement sous [À COMPLÉTER : 90 jours]. |
| Photo d'un élève | Jusqu'au retrait de l'accord ou à la demande de l'école. **Le retrait de l'accord efface la photo immédiatement.** [À COMPLÉTER : effacement automatique au départ de l'élève, pas encore construit] |
| Tentatives de connexion | 90 jours |
| Données techniques des envois hors ligne | 60 jours |
| Journal des actions | [À COMPLÉTER : durée, par exemple 5 ans] |
| Compte du personnel | Jusqu'à sa suppression |

## 6. Vos droits
- **Parents ou tuteurs** : vous pouvez demander à l'école de voir les données de votre enfant, de les corriger, ou de retirer la photo. L'école est votre premier contact.
- **Personnel de l'école** : vous pouvez demander à voir, corriger ou supprimer vos données à [À COMPLÉTER : contact].
- Nous répondons dans un délai de [À COMPLÉTER : 30] jours.
- [À COMPLÉTER par le juriste : autorité de protection des données compétente en RDC, s'il y en a une, et comment la saisir.]

## 7. Enfants
Les élèves sont des mineurs. C'est pourquoi :
- ils n'ont jamais de compte ;
- seules les données utiles à la présence sont gardées ;
- la photo est facultative et soumise à l'accord écrit d'un parent ou tuteur.

## 8. Cookies
Le site n'utilise que les cookies nécessaires : celui de la connexion et un identifiant anonyme d'appareil pour la sécurité. Il n'y a pas de cookie de publicité ni de mesure d'audience.

## 9. Changements
En cas de changement important, les écoles sont prévenues dans l'application avant qu'il s'applique.

## 10. Contact
[À COMPLÉTER : nom, téléphone / WhatsApp, e-mail, adresse].
