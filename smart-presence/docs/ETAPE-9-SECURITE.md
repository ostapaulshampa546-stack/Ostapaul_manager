# Étape 9 — Audit de sécurité

Fait le 2026-12-08 sur « presence-qr-prototype » (base vide, données fictives) et sur le code de l'application.
Tests : 418 vérifications dans la base + 107 tests du code serveur, tous réussis.

## Résultat point par point (règles « non négociables »)
| Règle | État |
|---|---|
| Chaque école isolée par des règles d'accès | ✅ Règles actives sur toutes les tables (publiques et internes). |
| Aucune écriture directe depuis le navigateur | ✅ Aucun droit d'écriture pour les visiteurs ni les comptes : tout passe par des fonctions serveur qui vérifient le rôle. |
| Photos dans un stockage privé | ✅ Espace « photos-eleves » privé (JPEG seulement, 500 Ko max), aucune règle d'accès publique. Chaque photo est remise une par une par le serveur, après vérification des droits, jamais gardée en cache (plus sûr qu'un lien temporaire). |
| Journal impossible à modifier | ✅ Modification, effacement et vidage du journal refusés par la base. |
| Limites de tentatives | ✅ Connexion et codes de secours limités (par numéro, appareil, adresse). Scan : 120 par minute et par personne au plus. |
| HTTPS et en-têtes de sécurité | ✅ HTTPS imposé (HSTS), pas d'affichage dans un autre site, caméra seulement pour le site. **Nouveau** : chaque page a un jeton unique, les scripts « en ligne » ne sont plus admis. |
| Photos d'enfants : accord préalable | ✅ Aucune photo acceptée sans accord enregistré ; retrait de l'accord = photo effacée. |

## Corrigé pendant l'audit
1. Six fonctions internes (contrôle du scan, de l'appel, de la correction du jour) pouvaient être appelées
   par n'importe qui sur internet. Elles ne renvoyaient que « oui/non » ou des identifiants, mais c'était une porte
   inutile : fermée. Les nouvelles fonctions sont désormais fermées par défaut.
2. Tables internes (tentatives de connexion, codes de secours, invitations…) : règles d'accès ajoutées
   en plus de l'absence de droits (double serrure).
3. Ménage automatique chaque nuit : reçus d'envoi hors ligne de plus de 60 jours, tentatives de connexion
   de plus de 90 jours. Le journal des actions et les scans ne sont jamais effacés.
4. Politique de contenu : jeton unique par page au lieu d'autoriser tous les scripts « en ligne ».
5. Un test dépendait de la date du jour : corrigé.

## Remarques sans danger (expliquées)
- L'outil de Supabase signale 48 fonctions « appelables par un compte connecté » : c'est voulu. Ce sont
  les actions de l'application ; chacune vérifie l'école et le rôle avant d'agir (contrôlé une par une).
- Bibliothèques : `exceljs` (fichiers Excel) contient des défauts connus, mais seulement pour **lire** des fichiers
  envoyés par d'autres ; l'application ne fait qu'en **créer**. `postcss` (dans Next.js) ne sert qu'à la fabrication du
  site, pas pendant son utilisation. À mettre à jour plus tard (Next.js 16 : gros changement, à tester à part).

## À faire par Paul avant la mise en service (réglages, pas de code)
- Supabase → Authentication : connexion par téléphone + mot de passe seulement ; inscriptions publiques gérées par
  l'application ; durée de session ; protection contre les mots de passe divulgués si disponible.
- Vercel : clés secrètes saisies par vous (jamais dans le chat) ; Turnstile (anti-robot) avec vos propres clés.
- Sauvegardes quotidiennes de la base activées (offre payante de Supabase).

## Reste à faire (à la première mise en ligne privée, avec votre accord)
- Essai sur un vrai téléphone Android : caméra, lampe, scan sans internet, installation de l'application.
- Vérifier les en-têtes sur l'adresse réelle (HTTPS).
