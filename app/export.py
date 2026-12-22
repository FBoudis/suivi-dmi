"""Téléchargements : tableau d'audit (classeur Excel, nominatif) et synthèse (page imprimable, sans aucun IEP)."""
import html as H
import io
from collections import Counter

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

import chemins
import donnees
import stock

SOURCES = ["Croisement", "HMBloc", "Compte rendu", "CORA", "EDS"]


def fr(d):
    return "/".join(reversed(d.split("-"))) if d else ""


def assembler(audit):
    """Colonnes choisies et poses, avec les réponses de l'équipe appliquées."""
    cat = {c["colonne"]: c for c in chemins.lire_json(chemins.MOTEUR / "catalogue.json", [])}
    reg = audit["reglages"]
    cols = sorted((cat[c] for c in reg.get("cols", []) if c in cat), key=lambda c: SOURCES.index(c["source"]))
    champs = [(c["colonne"], c["libelle"], c["source"]) for c in cols] + [(p["k"], p["l"], "Mes colonnes") for p in reg.get("perso", [])]
    rep = stock.reponses(audit["id"])
    lignes = []
    for p in donnees.poses(audit["run"]) if donnees.job_valide(audit["run"]) else []:
        r = rep.get(p["id"], {"f": {}, "com": "", "disc": False, "lu": None})
        val = {k: r["f"].get(k, {}).get("v", p["v"].get(k, "")) for k, _, _ in champs}
        choisies = {k for k, _, _ in champs}
        alertes = []
        for c in p["cts"]:
            cle = c["col"] if c["col"] in choisies else "ctl:" + c["ctl"]
            if not r["f"].get(cle, {}).get("ok"):
                alertes.append((cat[c["col"]]["libelle"] if c["col"] in cat else c["l"], c["t"]))
        statut = "Relu" if r["lu"] else "À discuter" if r["disc"] else "À relire"
        lignes.append({"p": p, "r": r, "v": val, "al": alertes, "st": statut})
    return champs, lignes


def _feuille(wb, titre, entetes, lignes, largeur=22):
    ws = wb.create_sheet(titre)
    ws.append(entetes)
    for l in lignes:
        ws.append([None if x == "" else x for x in l])
    for rang in ws.iter_rows():
        for c in rang:
            if isinstance(c.value, str):
                c.data_type = "s"   # jamais une formule, même si le texte commence par « = »
            c.alignment = Alignment(wrap_text=True, vertical="top")
    for c in ws[1]:
        c.font = Font(bold=True, color="FFFFFF")
        c.fill = PatternFill("solid", fgColor="0C4A50")
    for i in range(1, len(entetes) + 1):
        ws.column_dimensions[get_column_letter(i)].width = largeur
    ws.freeze_panes = "B2"
    ws.auto_filter.ref = ws.dimensions
    return ws


def _sain(x):
    return "".join(c for c in str(x)[:32000] if c >= " " or c in "\n\t")


def classeur(audit):
    champs, lignes = assembler(audit)
    noms = {u["id"]: u["nom"] for u in stock.utilisateurs()}
    lib = {k: l for k, l, _ in champs}
    wb = Workbook()
    wb.remove(wb.active)
    ws = _feuille(wb, "Audit", ["IEP", "Date de pose", "Statut", *[l for _, l, _ in champs], "Points à vérifier", "Commentaire", "Relu par"],
                  [[x["p"]["iep"], fr(x["p"]["date"]), x["st"], *[_sain(x["v"][k]) for k, _, _ in champs],
                    _sain("\n".join(f"{a} : {t}" for a, t in x["al"])), _sain(x["r"]["com"]), noms.get(x["r"]["lu"], "")] for x in lignes])
    gras = Font(bold=True)
    for i, x in enumerate(lignes, 2):
        for j, (k, _, _) in enumerate(champs, 4):
            if "v" in x["r"]["f"].get(k, {}):
                ws.cell(i, j).font = gras   # corrigé ou rempli par l'équipe
    _feuille(wb, "Preuves", ["IEP", "Date de pose", "Élément", "Passage", "Document", "Date du document"],
             [[x["p"]["iep"], fr(x["p"]["date"]), lib.get(k, k), _sain(e["txt"]), _sain(e.get("t", "")), fr(e.get("d", ""))]
              for x in lignes for k, r in x["r"]["f"].items() for e in r["ev"]], 30)
    _feuille(wb, "Historique", ["Date", "Auteur", "Dossier", "Élément", "Contenu"],
             [[d, noms.get(a, a or ""), p or "", lib.get(c, c), _sain(t)] for d, a, p, c, t in stock.historique(audit["id"])], 26)
    b = io.BytesIO()
    wb.save(b)
    return b.getvalue()


def synthese(audit):
    champs, lignes = assembler(audit)
    n = len(lignes)
    e = H.escape
    per = audit["config"].get("perimetre", {})
    def tab(titres, rangs):
        return "<table><tr>" + "".join(f"<th>{e(t)}</th>" for t in titres) + "</tr>" + "".join(
            "<tr>" + "".join(f"<td>{e(str(c))}</td>" for c in r) + "</tr>" for r in rangs) + "</table>"
    pct = lambda k: f"{round(100 * k / n)} %" if n else ""
    st = Counter(x["st"] for x in lignes)
    al = Counter(a for x in lignes for a, _ in x["al"])
    blocs = [f"<h1>{e(audit['nom'])}</h1><p>{e(audit['config'].get('dispositif', {}).get('nom', ''))}, poses du {fr(per.get('date_debut', ''))} "
             f"au {fr(per.get('date_fin', ''))}. {n} poses, {st['Relu']} dossiers relus, {st['À discuter']} à discuter.</p>",
             "<h2>Points à vérifier</h2>" + (tab(["Point", "Dossiers", "Part"], [(a, k, pct(k)) for a, k in al.most_common()]) if al else "<p>Aucun.</p>")]
    for k, l, s in champs:
        if s == "Croisement":
            blocs.append(f"<h2>{e(l)}</h2>" + tab(["Résultat", "Poses", "Part"], [(v or "Absent", c, pct(c)) for v, c in Counter(x["v"][k] for x in lignes).most_common()]))
    for p in audit["reglages"].get("perso", []):
        if p.get("o"):   # réponses fermées seulement : un texte libre peut contenir des éléments identifiants
            blocs.append(f"<h2>{e(p['l'])}</h2>" + tab(["Réponse", "Poses", "Part"], [(v or "À remplir", c, pct(c)) for v, c in Counter(x["v"][p["k"]] for x in lignes).most_common()]))
    blocs.append("<h2>Éléments renseignés</h2>" + tab(["Élément", "Source", "Poses renseignées", "Part"],
                 [(l, s, c, pct(c)) for k, l, s in champs for c in [sum(bool(x["v"][k]) for x in lignes)]]))
    return ("<!DOCTYPE html><html lang=fr><meta charset=utf-8><title>Synthèse</title><style>body{font:15px/1.5 system-ui,sans-serif;max-width:800px;"
            "margin:40px auto;padding:0 20px;color:#17211f}h1{font-size:28px}h2{font-size:18px;margin:32px 0 8px;break-after:avoid}table{border-collapse:collapse;width:100%}"
            "th,td{text-align:left;padding:6px 10px 6px 0;border-bottom:1px solid #d5d9d4}th{color:#5a6663;font-weight:500}tr{break-inside:avoid}</style><body>"
            + "".join(blocs) + "</body></html>")
