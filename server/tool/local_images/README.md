# Images des candidats fictifs

Les photos et les logos des six candidats fictifs de `local_seed.sql`, qu'on voit sur les captures des stores, de la vitrine, du kit presse et du carrousel LinkedIn.

- **`photos/` :** des dessins du style « Lorelei » de Lisa Wischofsky, tirés de [DiceBear](https://www.dicebear.com/styles/lorelei/) le 23 novembre 2026, et réglés à la main : coiffure, yeux, sourire. Le style est sous licence CC0 : libre pour tout usage, sans crédit obligatoire. Ce sont des dessins plutôt que des visages réalistes : on voit tout de suite qu'ils sont fictifs, et aucun ne peut passer pour un vrai candidat. Chaque fond reprend la couleur de l'ancien rond du candidat.
- **`logos/` :** les logos des partis fictifs, dessinés dans `logos.html` : la lettre grecque du parti dans un insigne, puis son nom. Une forme et une couleur par parti, et rien qui rappelle un vrai parti.

`local_seed.sql` contient ces images en base64. Après un changement ici, depuis `server/tool/` :

    python3 -I local_images/embed.py

Le script redessine les logos avec Chrome, les recadre avec `magick`, puis recopie photos et logos dans `local_seed.sql`.
