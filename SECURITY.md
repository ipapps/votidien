# Sécurité

## Signaler une faille

Ne la signalez pas dans une issue publique. Deux moyens, en privé :

- sur GitHub, onglet **Security**, bouton **Report a vulnerability** ;
- par e-mail, à [ceo@ipapps.dev](mailto:ceo@ipapps.dev).

Dites ce que vous avez trouvé, comment le reproduire, et ce que cela permet. Une fois la faille corrigée, elle peut être rendue publique, avec votre nom si vous le souhaitez.

Votidien est un projet non commercial : il n'y a pas de prime.

## Ce qui est concerné

- l'application iOS et Android, dans sa dernière version ;
- l'API, `api.votidien.ipapps.dev` ;
- le site et les fichiers publics des résultats, `votidien.ipapps.dev` ;
- le code de ce dépôt.

Ce qui compte le plus : tout ce qui permettrait de relier un vote à une personne, de voter plus d'une fois par tour, de modifier un résultat publié ou d'atteindre le back-office.

## Les règles

- **Essayez d'abord sur votre machine.** `server/tool/local.sh` démarre tout le serveur, sans compte ni clé.
- **En production, ne touchez qu'à votre propre compte.** N'accédez à aucune donnée d'un autre votant.
- **Pas de test de charge, de déni de service, de votes automatisés ni d'ingénierie sociale.**
- **Les services tiers** (Cloudflare, OVH, Apple, Google) relèvent de leurs propres programmes.

Une recherche menée de bonne foi dans ces règles ne fera l'objet d'aucune poursuite de la part d'I.P.APPS.

## Ce qui n'est pas une faille

- **La clé privée de `server/crates/api/src/test_rsa_key.pem`.** Elle ne sert qu'aux tests, où elle signe de faux jetons, et ne protège rien.
- **Les identifiants de `app/config/production.json`**, les identifiants OAuth de Google et le numéro de projet Google Cloud. Une application les embarque toujours : ils sont publics par nature.
