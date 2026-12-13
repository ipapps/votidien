# Changelog

Les versions de Votidien envoyées sur l'App Store et Google Play. Le numéro de build suit la version, entre parenthèses.

Le code est public depuis la 0.3.0 : chaque version a désormais son tag, `v0.3.0` et les suivants. La 0.1.0 et la 0.2.0 sont antérieures et n'en ont pas.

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
