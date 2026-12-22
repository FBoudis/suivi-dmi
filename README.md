# Moteur dispositifs : suivi des dispositifs médicaux implantables

Moteur R et application (à venir) pour retrouver les **poses d'un dispositif médical** au CHU de Lille
à partir d'une liste d'IEP, de codes LPP ou des comptes rendus opératoires, et les décrire :
patient, séjour (GHM, DP, DR), intervention au bloc, actes CCAM, motif, produit et numéro de lot.

Premier cas d'usage : enveloppe antibactérienne **TYRX** (LPP 3412370).

| Dossier | Contenu |
|---|---|
| `moteur/` | moteur R (voir `moteur/README.md`) |
| `app/` | application web locale, voir `app/README.md` |
| `docs/` | synthèse de l'exploration des sources |
| `exploration/` | requêtes d'exploration (métadonnées et comptages) |
| `reference/` | première itération descriptive |

Emplacement : le dépôt est le dossier `04_STREAMLIT/` d'une demande DIM. Les sorties sont écrites
à côté, dans `../03_LIVRABLES/moteur/` (hors dépôt).

```
DIMA 3849/
├── 01_SOURCES/
├── 02_TRAVAIL/
├── 03_LIVRABLES/moteur/   sorties des jobs (hors Git)
└── 04_STREAMLIT/          ce dépôt
```

Démarrage rapide (RStudio, répertoire de travail = `04_STREAMLIT/`) :

```r
source("moteur/run_extraction.r", encoding = "utf-8")
res <- run_extraction("moteur/config/tyrx.json")
```

Fabio BOUDIS, DIM, CHU de Lille.
