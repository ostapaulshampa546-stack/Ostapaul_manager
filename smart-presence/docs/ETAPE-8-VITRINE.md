# Étape 8 — Site vitrine

Page d'accueil (`/`) : `app/src/app/page.tsx` et `app/src/components/vitrine/FloatingCard.tsx`.

## Ce que voit le visiteur
1. Titre « La présence des élèves, en un scan. », boutons « Créer mon école » (`/inscription`) et « Se connecter ».
2. Une carte d'élève qui flotte et tourne : recto (photo, nom, matricule), puis verso (QR). Toucher la carte l'arrête.
3. Trois atouts : sans internet, photo à l'écran, tableaux PDF et Excel.
4. Le parcours en 6 étapes : téléphone, mot de passe et codes de secours, école, classes, élèves avec photo, cartes et scan.
5. Un second bouton « Créer mon école ».

## Téléphones modestes
- La 3D est faite en CSS (perspective, rotation) : rien de plus à télécharger, la page reste légère.
- Image fixe (recto et verso l'un sous l'autre, sans animation) si : animations réduites sur l'appareil,
  économiseur de données, réseau 2G, 2 cœurs ou moins, 1 Go de mémoire ou moins.
- La page s'affiche d'abord sans JavaScript ; la vérification de l'appareil se fait ensuite.

## Données
Carte de démonstration entièrement fictive (« Complexe scolaire Exemple », élève KABONGO MUKENDI Grâce).
Son QR contient un code fictif : le scan répond « carte inconnue ».
Pas de prix ni de témoignages : rien n'est encore décidé ou réel.

## Captures
46 téléphone (recto) · 47 la carte retournée (verso) · 48 image fixe · 49 ordinateur.
