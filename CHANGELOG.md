# Changelog

Les versions de Votidien envoyées sur l'App Store et Google Play. Le numéro de build suit la version, entre parenthèses.

Le code est public depuis la 0.3.0 : chaque version a désormais son tag, `v0.3.0` et les suivants. La 0.1.0 et la 0.2.0 sont antérieures et n'en ont pas.

## [1.0.1] (12), le 17 décembre 2026

### Modifié

- **Les grands caractères, écran par écran.** Jusqu'au plus grand texte du téléphone, chaque écran garde tout lisible :
  - le compte à rebours et « Aujourd'hui », dont la date passe dessous quand la place manque ;
  - les cartes du duel, qui s'allongent, avec une photo et un « Élu » qui grandissent ;
  - la course du 1er tour, dont les noms passent tous au-dessus des barres quand l'un d'eux serait coupé ;
  - les puces « 1er tour / 2nd tour », qui défilent de côté, et les quatre onglets, à une seule taille ;
  - la courbe d'un candidat, qui fait de la place à ses chiffres et garde trois dates quand quatre ne tiennent plus ;
  - les lignes de Tendances et de la fiche, qui passent sur deux niveaux, photos et chiffre en haut, texte dessous.

  À la taille normale, rien ne change.
- **Le vote au duel ne touche plus la reconduction.** Une reconduction en cours continue telle quelle, avec le candidat du 1er tour. Se connecter au bulletin du duel ne l'arrête plus.

### Corrigé

- Un tour clos sans aucun vote n'est plus annoncé comme la dernière clôture : les téléphones ne relisent plus l'historique toute la soirée en attendant des résultats qui ne viennent pas. Côté serveur, en ligne depuis le 17 décembre 2026.

### Qualité

- Les tests de tailles d'écran rendent aussi la course et le duel de la veille, la fiche d'un candidat et Tendances. Un mot coupé en deux et deux textes l'un sur l'autre les font échouer. L'app a 1 508 tests.

## [1.0.0] (11), le 17 décembre 2026

### Ajouté

- **L'iPad et les tablettes.** L'app remplit l'écran, debout ou couchée. Chaque écran garde sa colonne au milieu, et le bandeau bleu va d'un bord à l'autre. À partir de 900 points de large, l'accueil met la journée à gauche et les résultats d'hier soir à droite, comme le site.
- **Les grands caractères.** Le texte suit la taille choisie sur le téléphone jusqu'à deux fois, les titres et les chiffres jusqu'à 1,3 fois, comme les grands titres d'iOS. Un bouton grandit avec son libellé au lieu de le couper. Un lecteur d'écran lit la courbe d'un candidat en une phrase, de son premier à son dernier soir.
- **Le dernier rappel prévient.** Le téléphone connaît les rappels des sept prochains jours. Six jours après la dernière ouverture de l'app, le premier rappel du jour dit : « Vous n'avez pas ouvert Votidien depuis 6 jours. Vos rappels s'arrêtent ce soir. »
- **Le numéro de version**, en bas d'À propos.

### Modifié

- **Le duel ne parle plus de reconduction.** Son bulletin n'a plus de case. Une reconduction en cours continue, et le vote au duel la prolonge, toujours avec le candidat du 1er tour. Sans reconduction en cours, le duel n'en lance aucune.
- **Après un vote reconduit**, l'écran dit seulement : « Votre vote sera reconduit pendant 7 jours. »
- **Toucher l'onglet déjà ouvert** le ramène à son début.
- **Ce que garde l'app reste sur le téléphone.** Sur iOS, dans le trousseau de cet appareil seulement, hors des sauvegardes. Sur Android, ni sauvegarde ni transfert vers un nouveau téléphone.
- Le partage du 1er tour ne s'affiche plus sur l'onglet du duel, et une roue tourne pendant que la carte se prépare.
- « 1 soirée » au singulier, et « 8h » sur le site comme dans l'app.
- Une adresse inconnue du site de vote mène à la journée, et non plus à une page d'erreur en anglais.

### Corrigé

- Une erreur imprévue ne fige plus l'écran. Un vote accepté reste compté si le téléphone ne peut pas garder le choix, et un effacement qui échoue se refait au lieu de rester sur le chargement.
- La connexion Google qui échoue à démarrer réessaie à la connexion suivante, au lieu d'échouer jusqu'au redémarrage.
- Un rappel dû dans moins de 30 secondes ne fait plus échouer toute la liste.
- Revenir dans l'app pendant un effacement attend la fin de l'effacement, et un onglet caché ne relit plus rien.
- Un lien que le téléphone ne sait pas ouvrir ne casse rien.
- Tendances garde la mesure choisie pendant un chargement.

### Retiré

- L'Historique et les Résultats d'un jour, qu'aucun onglet ni lien n'ouvrait plus.

### Qualité

- Chaque ligne de l'app tourne dans au moins un test, et la mutation juge ces tests avant chaque version : l'app a 1 446 tests. La connexion du site a les siens, dans Chrome et sur la VM.

## [0.4.0] (10), le 13 décembre 2026

### Ajouté

- **Voter depuis le site.** Le bulletin est aussi sur `votidien.ipapps.dev`, avec un compte Google ou Apple. Le même compte n'a toujours qu'une voix par tour, dans l'application et sur le site. Ce vote ouvre après la mise en ligne de cette version.
- **Une explication de la reconduction.** Le « i » du bulletin dit comment un vote est reconduit, et quand il compte au 2nd tour.
- **Effacer ses votes avec un compte Apple** sur la page de suppression du site, qui n'acceptait que Google.

### Modifié

- **La reconduction est allumée d'avance.** « Reconduire pendant 7 jours » l'est dès l'ouverture du bulletin, et le bouton « Voter » le rappelle. Qui l'éteint, ou arrête sa reconduction dans À propos, la retrouve éteinte au vote suivant.
- **Le nombre de votants compte les votes reconduits dès l'ouverture du tour.** Ils s'ajoutaient d'un coup à la clôture.

### Corrigé

- L'accueil pouvait afficher un votant de trop juste après un vote.
- Un bulletin resté ouvert après la clôture est rechargé. Il pouvait envoyer un vote pour le duel du lendemain.
- Un vote et l'arrêt de sa reconduction s'enregistrent ensemble : une panne entre les deux laissait courir la reconduction.

## [0.3.0] (9), le 30 novembre 2026

### Ajouté

- **Le dernier vote en tête du bulletin.** Sous « Votre dernier vote », le candidat choisi la dernière fois, ou le vote blanc, est séparé des autres par un trait. Revoter pour lui ne demande plus de le chercher.
- **La reconduction sur l'accueil.** Quand un vote est reconduit, l'accueil dit « Vote d'hier reconduit » au 1er tour, avec un lien pour revoter. Au 2nd tour, le bouton reste : le duel ne reconduit un vote que si le candidat y est.
- **« A voté » plus visible.** Une fois le vote fait, l'accueil montre le tampon à côté de l'heure des résultats, et « A voté » en filigrane dans le bandeau bleu.

### Modifié

- La course des résultats rejoue chaque soir depuis le lancement, au 1er tour comme au duel, et non plus les quatorze derniers.
- Le serveur calcule ses dates dans le fuseau de Paris avec `jiff`, à la place de `chrono`.
- Le mode local montre des candidats fictifs dessinés, sans nom ni visage qui rappelle un responsable politique.

### Sécurité

- `url` passe en 2.5.9, qui corrige un dépassement de pile.

### Code ouvert

- Le code de l'application et du serveur est public, sous licence AGPL-3.0, avec un README et une politique de sécurité.

## 0.2.0 (7 et 8), les 17 et 18 novembre 2026

### Ajouté

- **L'accueil au fil de la journée.** Une frise montre le 1er tour puis le 2nd, avec le moment présent en rouge, et le bouton dit quel tour : « Voter au 1er tour ». Le titre des résultats dit de quel soir ils sont : « Hier soir », « Résultats du 1er tour » entre 18 h et 20 h, puis « Ce soir ».
- **L'onglet Candidats.** La liste par ordre alphabétique, sans score, et la fiche de chacun : son programme, sa courbe des quatorze derniers soirs et ses votants d'un vote à l'autre.

### Modifié

- L'heure des résultats s'écrit « 18h » sur l'écran du vote, comme sur l'accueil.
- L'App Store affiche le français comme langue de l'application.

## 0.1.0 (2 à 6), du 4 au 6 novembre 2026

Première version.

- **Deux tours par jour.** Le 1er tour de 8 h à 18 h, avec tous les candidats et le vote blanc. Le 2nd tour de 18 h à 20 h, en duel entre les deux premiers du jour.
- **Une voix par personne, par tour et par jour**, garantie par la connexion Apple ou Google.
- **La reconduction** d'un vote pendant 7 jours.
- **La cérémonie « A voté »** une fois le vote compté.
- **Les résultats du soir** en course de barres, la zone des qualifiés pour le 2nd tour, et le partage du dernier 1er tour.
- **L'onglet Tendances** : qui gagne des voix, qui en perd.
- **À propos** : les réglages, la politique de confidentialité, et l'effacement de ses votes.
- **Le site** : le direct en lecture seule et les badges des stores.

[0.4.0]: https://github.com/ipapps/votidien/tree/v0.4.0
[0.3.0]: https://github.com/ipapps/votidien/tree/v0.3.0
