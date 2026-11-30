# Moteur dispositifs : suivi des dispositifs médicaux implantables

Moteur R et application (à venir) pour retrouver les **poses d'un dispositif médical** au CHU de Lille
à partir d'une liste d'IEP, de codes LPP ou des comptes rendus opératoires, et les décrire :
patient, séjour (GHM, DP, DR), intervention au bloc, actes CCAM, motif, produit et numéro de lot.

Premier cas d'usage : enveloppe antibactérienne **TYRX** (LPP 3412370).

| Dossier | Contenu |
|---|---|
| `moteur/` | moteur R (voir `moteur/README.md`) |
| `app/` | application Streamlit (à venir) |
| `docs/` | synthèse de l'exploration des sources |
| `exploration/` | requêtes d'exploration (métadonnées et comptages) |
| `reference/` | première itération descriptive |

Démarrage rapide (RStudio, racine du dépôt) :

```r
source("moteur/run_extraction.r", encoding = "utf-8")
res <- run_extraction("moteur/config/tyrx.json")
```

Fabio BOUDIS, DIM, CHU de Lille.
