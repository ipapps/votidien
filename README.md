# Votidien

La présidentielle 2027 en un vote par jour. Dans la journée, chacun choisit son candidat. Le soir, Votidien publie les résultats de tous les votants.

- **Site :** [votidien.ipapps.dev](https://votidien.ipapps.dev)
- **iPhone :** [App Store](https://apps.apple.com/app/id6830698200)
- **Android :** [Google Play](https://play.google.com/store/apps/details?id=dev.ipapps.votidien)

## Pourquoi le code est ouvert

Votidien demande à chacun une opinion politique, chaque jour. Son code est public pour que chacun puisse vérifier ce que l'application envoie et ce que le serveur garde.

- **Ce que la base peut contenir** est écrit dans [`server/migrations/`](server/migrations). Pour chaque votant : une empreinte de son compte, la date de son premier vote, ses votes et sa reconduction. Ni e-mail, ni nom, ni adresse IP, ni identifiant Google ou Apple en clair.
- **L'application** ne contient aucun outil d'analyse ni de publicité.
- **Les engagements** sont ceux de la [politique de confidentialité](https://votidien.ipapps.dev/confidentialite).

## Comment ça marche

- **Deux tours par jour.** Le 1er tour, de 8 h à 18 h, avec tous les candidats et le vote blanc. Le 2nd tour, de 18 h à 20 h : le duel entre les deux premiers du jour.
- **Une voix par personne, par tour et par jour.** La connexion Apple ou Google ne sert qu'à le garantir. Le serveur transforme aussitôt l'identifiant du compte en empreinte, avec une clé secrète.
- **Les résultats** sont publiés à chaque clôture, en fichiers publics.

## Le dépôt

- **`app/`** : l'application Flutter, pour iOS et Android, et sa version web, le direct du site.
- **`server/`** : le serveur en Rust (API, clôtures, publication des résultats), avec PostgreSQL, Caddy et les migrations.
- **[`CHANGELOG.md`](CHANGELOG.md)** : ce que change chaque version. Chacune a son tag, de `v0.3.0` aux suivantes.

## Essayer sur sa machine

Sur macOS, avec Docker, Flutter et Rust par `rustup` (la version est fixée dans `server/rust-toolchain.toml`). Il ne faut aucun compte ni aucune clé : le serveur local remplace Google et Apple, et ses candidats sont fictifs.

```bash
server/tool/local.sh
```

Le serveur répond sur `http://127.0.0.1:3000`, avec six candidats fictifs et quatorze jours de votes inventés. Puis, dans un autre terminal :

```bash
cd app && flutter run -t lib/main_test.dart
```

Pour avancer l'horloge du serveur local :

```bash
curl -d 2027-01-12T16:59:50Z http://127.0.0.1:3000/local/time
```

## Les contrôles

Le code de Votidien est écrit avec Claude, l'IA d'Anthropic. Chaque partie a une seule commande qui dit si le travail est fini.

- **`app/tool/check.sh`** : le format, l'analyse, les règles des blocs, l'architecture en couches et les tests.
- **`server/tool/check.sh`** : les migrations, le cache SQL, le format, Clippy, les licences et failles des dépendances, et 100 % de couverture. Il lui faut `sqlx-cli`, `cargo-deny` et `cargo-llvm-cov`.
- **`server/tool/mutation.sh`** : la recherche de mutants avec `cargo-mutants`, à zéro survivant avant chaque version.

## Signaler un problème

Un bug : ouvrez une issue. Une faille de sécurité : ne l'ouvrez pas en public, suivez [SECURITY.md](SECURITY.md).

## Licence

Copyright 2026 I.P.APPS. Licence AGPL-3.0 : voir [LICENSE](LICENSE).

Le nom et le logo de Votidien ne sont pas couverts par la licence et ne peuvent pas être repris : voir [NOTICE](NOTICE).
