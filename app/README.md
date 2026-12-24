# Application Suivi DMI

Page web locale, servie par Python, au-dessus des sorties du moteur R (`moteur/`).

## Installer et lancer

```
pip install -r app/requirements.txt
```

```
python app/serveur.py
```

Sous Windows, double-cliquer sur `app/lancer.bat` : il crée au premier lancement un environnement Python réservé à
l'application (`%LOCALAPPDATA%\suivi_dmi`), pour ne pas toucher aux versions des autres projets. Le navigateur s'ouvre sur http://127.0.0.1:8765.
R doit être installé avec les paquets du moteur (voir `moteur/README.md`) ; les identifiants HMBloc restent dans `.Renviron`.

Pour essayer sans base, avec les données fictives des tests (TYRX et prothèse de hanche) : définir `SUIVI_DMI_FICTIF=1`.

| Variable | Rôle | Défaut |
|---|---|---|
| `SUIVI_DMI_SORTIES` | dossier des lancements et du travail de l'équipe | `technique.dossier_sortie` de `moteur/config/tyrx.json` |
| `RSCRIPT` | chemin de Rscript (aussi lu dans `.Renviron`) | PATH, registre Windows, puis disques du poste (`D:\Programmes\R\R-4.x`) |
| `PORT` | port local | `8765` |
| `SUIVI_DMI_FICTIF` | `1` : données fictives, dossier de sortie séparé | |

## Où sont les données (hors dépôt)

- `<sorties>/<job_id>/` : sorties du moteur, jamais modifiées. L'application y ajoute `_index.sqlite` (textes des documents,
  pour la lecture et la recherche) ; on peut l'effacer, il est refait à l'ouverture.
- `<sorties>/_audits.sqlite` : audits, corrections, colonnes de l'équipe, preuves, commentaires, historique. **À sauvegarder.**

Les réponses sont rattachées à la pose (IEP et date) : une relance du moteur les retrouve.

## Fichiers

- `serveur.py` : adresses de l'application ; `lancement.py` : lancement et suivi du moteur ; `donnees.py` : lecture des parquet,
  alertes, index et recherche ; `stock.py` : travail de l'équipe ; `export.py` : classeur et synthèse ; `static/` : interface.
- Éléments proposés : `moteur/catalogue.json`. Ajouter une ligne suffit pour qu'une colonne de `poses.parquet` soit proposée.
- Alertes : `_alerte()` dans `donnees.py` relie chaque contrôle du moteur à une colonne et à une phrase.

## Sécurité

- Écoute sur 127.0.0.1 seulement. Le choix du nom n'est **pas** une authentification : ne pas ouvrir sur le réseau avant
  d'ajouter les comptes CHU et HTTPS.
- La partie `technique` de la configuration (connexions, script DBConnect2) vient toujours du serveur, jamais du navigateur.
- Documents d'origine affichés dans un cadre isolé, sans script ni accès extérieur. Polices fournies, aucun appel à Internet.
- Le tableau téléchargé est nominatif (IEP, preuves). La synthèse ne contient que des comptages, sans IEP ni texte libre.

## Tester

```
python app/tests/test_app.py
```

Lance le vrai moteur sur données fictives (32 vérifications). Demande `httpx` en plus.
