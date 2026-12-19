"""Lecture des fichiers d'import (Excel .xlsx ou CSV), toutes feuilles comprises."""
import datetime
import io


class FichierIllisible(Exception):
    pass


def lire_lignes(fichier):
    """Retourne [(feuille, numero_ligne, {entete: valeur})] pour chaque ligne de données.

    - Excel : toutes les feuilles ; dans chacune, la 1re ligne non vide donne les en-têtes
      (en minuscules, espaces retirés). Les colonnes sans en-tête sont ignorées.
    - CSV : séparateur ; , ou tabulation détecté.
    Les lignes entièrement vides sont ignorées."""
    nom = (fichier.name or '').lower()
    contenu = fichier.read()
    feuilles = []
    try:
        if nom.endswith('.csv'):
            import csv
            texte = contenu.decode('utf-8-sig', errors='replace')
            dialecte = csv.Sniffer().sniff(texte[:2000], delimiters=';,\t')
            feuilles.append(('CSV', list(csv.reader(io.StringIO(texte), dialecte))))
        else:
            import openpyxl
            wb = openpyxl.load_workbook(io.BytesIO(contenu), read_only=True, data_only=True)
            for ws in wb.worksheets:
                feuilles.append((ws.title, [list(r) for r in ws.iter_rows(values_only=True)]))
            wb.close()
    except Exception as e:
        raise FichierIllisible(str(e))

    resultat = []
    for titre, lignes in feuilles:
        entetes = None
        for num, ligne in enumerate(lignes, start=1):
            if not any(str(c).strip() for c in ligne if c is not None):
                continue
            if entetes is None:
                entetes = [str(c or '').strip().lower() for c in ligne]
                continue
            valeurs = {}
            for i, h in enumerate(entetes):
                if h and i < len(ligne):
                    valeurs[h] = ligne[i]
            resultat.append((titre, num, valeurs))
    return resultat


def texte(val):
    if val is None:
        return ''
    if isinstance(val, float) and val.is_integer():
        val = int(val)
    return str(val).strip()


def date(val):
    """Date Excel, « jj/mm/aaaa », « aaaa-mm-jj » ou vide → date | None ; ValueError si illisible."""
    if val in (None, ''):
        return None
    if isinstance(val, datetime.datetime):
        return val.date()
    if isinstance(val, datetime.date):
        return val
    s = str(val).strip()
    if not s:
        return None
    for fmt in ('%d/%m/%Y', '%Y-%m-%d', '%d-%m-%Y', '%d/%m/%y', '%d.%m.%Y'):
        try:
            return datetime.datetime.strptime(s.split(' ')[0], fmt).date()
        except ValueError:
            pass
    raise ValueError(f"date « {s} » illisible (attendu jj/mm/aaaa)")
