# Étape 3 — Inscription et connexion (en français simple)

**3a (faite) : la base et les règles de sécurité.** Installées dans « presence-qr-prototype », base vide.
**3b (faite) : les écrans.** Application dans `app/`, captures dans `design/ecrans/`. Pas encore en ligne.

Fichiers : `supabase/migrations/20261207000003_accounts.sql`, `app/src/lib/security/`
Tests : 111 vérifications dans la base + 44 tests du code serveur, tous réussis.

## Le principe
- On s'inscrit avec son **numéro (+243…)** et un **mot de passe**. Aucun e-mail, aucun SMS.
- Le service de connexion de Supabase exige une adresse : le serveur en fabrique une, cachée,
  à partir du numéro (`243812345678@telephone.smartpresence.invalid`). Elle n'est jamais montrée
  et aucun message ne peut y partir.
- Les comptes sont créés **par notre serveur**, jamais directement depuis le navigateur :
  c'est lui qui vérifie l'anti-robot, les limites et le mot de passe.
- **Aucun mot de passe et aucun code de secours n'entre dans la base.** Le serveur n'y met
  qu'une empreinte calculée avec une clé secrète gardée hors de la base.

## Le mot de passe
- 10 caractères minimum.
- Refusés : mots de passe courants (motdepasse, azerty, Kinshasa2026, Jésus-Christ123…),
  suites (1234567890), répétitions, son propre numéro, son propre nom.
- Conseil affiché : « une phrase à vous, par exemple trois mots » (`manguier bleu du lundi`).

## Les 8 codes de secours
- Format `ABCDE-FGHJK`, sans lettres ou chiffres faciles à confondre (0/O, 1/I/L).
- Affichés **une seule fois** à l'inscription, à noter ou imprimer.
- Chaque code ne sert qu'une fois. Après usage : 8 nouveaux codes, les anciens ne marchent plus.

## La double authentification
- Par application (Google Authenticator, Microsoft Authenticator…), sans SMS.
- **Obligatoire pour propriétaire et administrateur** : tant qu'elle n'est pas faite,
  la base ne leur montre **rien** (vérifié).

## Protection contre les faux comptes et les pirates
| Situation | Règle |
|---|---|
| Mots de passe faux | 5 erreurs en 15 min sur un numéro → numéro bloqué 15 min |
| Attaque depuis une même adresse | 30 erreurs en 15 min → adresse bloquée 15 min |
| Inscriptions par appareil | 3 par heure |
| Inscriptions par adresse | 20 par heure (large : en RDC, beaucoup de téléphones partagent la même adresse) |
| Robots | Anti-robot gratuit (Cloudflare Turnstile) à l'inscription — à l'étape 3b |

Les codes de secours comptent comme des tentatives : un numéro bloqué ne peut pas les essayer.

## Mot de passe oublié
| Niveau | Qui | Comment |
|---|---|---|
| 1 | Un autre propriétaire ou administrateur de l'école | Avec sa double authentification. Pas pour soi-même. Pas pour quelqu'un qui travaille aussi dans une autre école. |
| 2 | La personne elle-même | Numéro + un code de secours + nouveau mot de passe, puis 8 nouveaux codes |
| 3 | L'équipe SMART PRESENCE | Après vérification de la lettre signée et cachetée et de la pièce d'identité. Exécution **48 heures** plus tard. Pendant ces 48 heures, la personne ou un administrateur peut **contester** et bloquer la demande. |

À chaque fois : inscription au journal de l'école, notification à la personne et à tous
les propriétaires et administrateurs.

## Les écrans (étape 3b, faits)
1. **Inscription** : nom complet, numéro, mot de passe (deux fois), anti-robot.
2. **Codes de secours** : les 8 codes, bouton « Imprimer », case « J'ai noté mes codes » obligatoire.
3. **Double authentification** (propriétaire, administrateur) : scanner le QR avec l'application,
   taper le code à 6 chiffres.
4. **Connexion** : numéro + mot de passe, puis code à 6 chiffres si besoin.
5. **Mot de passe oublié** : les trois niveaux expliqués simplement.

## Réglages que Paul fera dans Supabase (je guiderai pas à pas, à l'étape 3b)
- Désactiver « Allow new users to sign up » (seul notre serveur crée les comptes).
- Longueur minimale du mot de passe : 10.
- Vérifier que la double authentification par application (TOTP) est activée.
- Créer une clé anti-robot gratuite Cloudflare Turnstile.

## Remarque du contrôle de sécurité Supabase
Trois fonctions sont appelables par un utilisateur connecté : réinitialiser le mot de passe
d'un membre, contester une réinitialisation, marquer une notification comme lue.
C'est voulu : chacune vérifie elle-même les droits (rôle, double authentification, école).

## Étape 3b — ce qui est fait
- Écrans : accueil, inscription (3 étapes), codes de secours (impression, case obligatoire),
  double authentification (QR + code à 6 chiffres, ou clé à taper), connexion, code de connexion,
  « J'ai perdu mon téléphone », mot de passe oublié (3 niveaux + formulaire niveau 2), mon compte
  (état de la double authentification, codes restants, notifications, nouveaux codes, déconnexion).
- Après un refus, le nom, le numéro et le code restent remplis ; les mots de passe sont effacés.
- Pages privées inaccessibles sans connexion ; page « Mon compte » exige le code à 6 chiffres
  si la double authentification est active.
- Changement de mot de passe par code de secours : les autres appareils sont déconnectés.
- En-têtes de sécurité (HTTPS strict, interdiction d'affichage dans un cadre, politique de contenu).
- Pages légères : environ 104 Ko au premier chargement.

## Pour l'essai réel (avec l'accord de Paul)
1. Dans Supabase → Authentication : désactiver « Allow new users to sign up » ; longueur minimale
   du mot de passe : 10 ; vérifier que TOTP (application d'authentification) est activé.
2. Créer un compte Cloudflare et une clé Turnstile (en attendant : clés d'essai officielles).
3. Mettre l'application en ligne en **aperçu privé** sur Vercel, avec les secrets saisis par Paul
   directement dans Vercel (clé serveur Supabase, SP_HMAC_SECRET, clé Turnstile) — jamais dans le chat.
4. Premier essai : vérifier que Supabase accepte l'identifiant caché `…@telephone.smartpresence.invalid`.
   Sinon, utiliser un sous-domaine d'OSTAPAUL MANAGER sans boîte aux lettres.

## Points à revoir à l'audit de sécurité
- La politique de contenu autorise encore les scripts « en ligne » (nécessaire à Next.js) :
  à remplacer par des jetons uniques par page avant la mise en service.
