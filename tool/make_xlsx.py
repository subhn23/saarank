#!/usr/bin/env python3
"""Writes synthetic .xlsx test files.

make_xlsx.py fixture OUT.xlsx      small workbook covering the awkward cases
make_xlsx.py sales OUT.xlsx ROWS   large sales sheet
"""
import random
import sys
import zipfile
from xml.sax.saxutils import escape

NS = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'
RNS = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"'


def ref(c, r):
    name = ''
    c += 1
    while c:
        c, rem = divmod(c - 1, 26)
        name = chr(65 + rem) + name
    return f'{name}{r}'


class Book:
    def __init__(self):
        self.strings = []
        self.index = {}

    def cell(self, c, r, value, style=0, kind=None):
        a = f'r="{ref(c, r)}"' + (f' s="{style}"' if style else '')
        if value is None:
            return f'<c {a}/>'
        if kind == 'inline':
            return f'<c {a} t="inlineStr"><is><t>{escape(value)}</t></is></c>'
        if kind:
            return f'<c {a} t="{kind}"><v>{escape(str(value))}</v></c>'
        if isinstance(value, str):
            if value not in self.index:
                self.index[value] = len(self.strings)
                self.strings.append(value)
            return f'<c {a} t="s"><v>{self.index[value]}</v></c>'
        return f'<c {a}><v>{value}</v></c>'

    def save(self, path, sheets):
        with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
            names = ''.join(
                f'<sheet name="{escape(n)}" sheetId="{i}" r:id="rId{i}"/>'
                for i, (n, _) in enumerate(sheets, 1))
            z.writestr('xl/workbook.xml', f'<workbook {NS} {RNS}><sheets>{names}</sheets></workbook>')
            rels = ''.join(
                f'<Relationship Id="rId{i}" Target="worksheets/sheet{i}.xml"/>'
                for i in range(1, len(sheets) + 1))
            z.writestr('xl/_rels/workbook.xml.rels', f'<Relationships>{rels}</Relationships>')
            for i, (_, rows) in enumerate(sheets, 1):
                z.writestr(f'xl/worksheets/sheet{i}.xml',
                           f'<worksheet {NS}><sheetData>{"".join(rows)}</sheetData></worksheet>')
            # Styles: 0 general, 1 built-in date, 2 custom date, 3 six-digit code, 4 time.
            z.writestr('xl/styles.xml', f'<styleSheet {NS}><numFmts>'
                       '<numFmt numFmtId="164" formatCode="dd\\-mmm\\-yyyy"/>'
                       '<numFmt numFmtId="165" formatCode="000000"/></numFmts><cellXfs>'
                       '<xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="164"/>'
                       '<xf numFmtId="165"/><xf numFmtId="20"/></cellXfs></styleSheet>')
            z.writestr('xl/sharedStrings.xml', f'<sst {NS}>' + ''.join(
                f'<si><t xml:space="preserve">{escape(s)}</t></si>' for s in self.strings) + '</sst>')


def row(r, cells):
    return f'<row r="{r}">{"".join(cells)}</row>'


def fixture(path):
    b = Book()
    c = b.cell
    data = [
        row(1, [c(0, 1, 'Sales report')]),
        row(3, [c(i, 3, v) for i, v in enumerate(['तारीख', 'क्षेत्र', 'amount', 'code', 'paid', 'at'])]),
        row(4, [c(0, 4, 46113, 1), c(1, 4, 'पूर्व'), c(2, 4, 123456), c(3, 4, 7001, 3),
                c(4, 4, 1, kind='b'), c(5, 4, 0.375, 4)]),
        row(5, [c(0, 5, 46114.5, 2), c(1, 5, 'North & <West>', kind='inline'),
                c(2, 5, 0.30000000000000004), c(3, 5, 751001, 3), c(4, 5, 0, kind='b')]),
        row(6, [c(0, 6, None), c(2, 6, '#DIV/0!', kind='e'), c(6, 6, 'note', kind='str')]),
        row(7, [c(0, 7, None, 1)]),
    ]
    other = [row(1, [c(0, 1, 'a'), c(1, 1, 'b')]), row(2, [c(0, 2, 1), c(1, 2, 2)])]
    b.save(path, [('Data', data), ('दूसरी', other)])


def sales(path, count):
    random.seed(7)
    b = Book()
    head = ['order_id', 'order_date', 'region', 'क्षेत्र', 'city', 'product', 'category',
            'salesperson', 'quantity', 'unit_price', 'sales_amt', 'discount', 'pin_code',
            'status', 'remarks']
    rows = [row(1, [b.cell(i, 1, h) for i, h in enumerate(head)])]
    regions = [('North', 'उत्तर'), ('South', 'दक्षिण'), ('East', 'पूर्व'), ('West', 'पश्चिम')]
    for n in range(1, count + 1):
        r = n + 1
        region = random.choice(regions)
        q, p = random.randint(1, 20), round(random.uniform(50, 5000), 2)
        values = [n, None, region[0], region[1], f'City {random.randrange(50)}',
                  f'Item {random.randrange(200)}', f'Cat {random.randrange(8)}',
                  f'Rep {random.randrange(30)}', q, p, round(q * p), random.choice([0, 5, 10]),
                  random.randint(700000, 759999), random.choice(['Paid', 'Due', 'Returned']), 'ok']
        cells = [b.cell(i, r, v) for i, v in enumerate(values) if i != 1]
        cells.insert(1, b.cell(1, r, 45658 + random.randrange(720), 1))
        rows.append(row(r, cells))
    b.save(path, [('Sales', rows)])


if __name__ == '__main__':
    if sys.argv[1] == 'fixture':
        fixture(sys.argv[2])
    else:
        sales(sys.argv[2], int(sys.argv[3]))
