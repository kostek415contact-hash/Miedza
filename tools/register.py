#!/usr/bin/env python3
"""Builds assets/register.json.gz from the two spreadsheets published by the
Ministry of Agriculture (gov.pl):

    python3 tools/register.py rejestr_sor_YYYYMMDD.xlsx Rejestr_zastosowanie.xlsx

Needs openpyxl.
"""
import gzip
import json
import pathlib
import re
import sys

import openpyxl


def text(value):
    if value is None:
        return ""
    value = str(value).replace("_x000D_", " ")
    return re.sub(r"\s+", " ", value).strip()


def rows(path, sheet=None):
    book = openpyxl.load_workbook(path, read_only=True)
    data = (book[sheet] if sheet else book.active).iter_rows(values_only=True)
    header = [text(h) for h in next(data)]
    return [dict(zip(header, map(text, row))) for row in data]


def main(register, uses):
    date = re.search(r"(\d{4})(\d{2})(\d{2})", pathlib.Path(register).name)
    if not date:
        sys.exit("the register file name has no date")
    strings, index = [], {}

    def s(value):
        if value not in index:
            index[value] = len(strings)
            strings.append(value)
        return index[value]

    usage = rows(uses)
    use_until = {u["NrZezw"]: u["TerminDoStosowania"][:10] for u in usage}
    products, number = [], {}
    for r in rows(register, "Rejestr śor"):
        permit = r["Nr zezwolenia na dopuszczenie do obrotu środka ochrony roślin"]
        name = r["Nazwa środka ochrony roślin"]
        if not permit or not name or permit in number:
            continue
        number[permit] = len(products)
        products.append([name, permit, s(r["Rodzaj środka"]), use_until.get(permit, "")])
    out = [
        [number[u["NrZezw"]], s(u["uprawa"]), s(u["agrofag"]), s(u["dawka"]), s(u["termin"])]
        for u in usage
        if u["NrZezw"] in number
    ]
    data = {"date": "-".join(date.groups()), "strings": strings, "products": products, "uses": out}
    raw = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode()
    target = pathlib.Path(__file__).parent.parent / "assets" / "register.json.gz"
    target.write_bytes(gzip.compress(raw, 9, mtime=0))
    print(f"{len(products)} products, {len(out)} uses, {target.stat().st_size} bytes")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
