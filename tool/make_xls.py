#!/usr/bin/env python3
"""Writes the synthetic legacy .xls test file. Needs `pip install xlwt`.

make_xls.py OUT.xls
"""
import datetime
import sys

import xlwt

book = xlwt.Workbook()
day = xlwt.easyxf(num_format_str='YYYY-MM-DD')

sheet = book.add_sheet('Vehicles')
for c, v in enumerate(['vehicle', 'bought', 'fee', 'क्षेत्र', 'active']):
    sheet.write(0, c, v)
rows = [
    ['XX01AB0001', datetime.date(2026, 4, 1), 1200.5, 'पूर्व', True],
    ['XX02CD0002', datetime.date(2026, 4, 2), 900.0, 'पश्चिम', False],
]
for r, row in enumerate(rows, 1):
    for c, v in enumerate(row):
        sheet.write(r, c, v, day) if c == 1 else sheet.write(r, c, v)

book.add_sheet('Empty')
owners = book.add_sheet('Owners')
for r, row in enumerate([['vehicle', 'owner'], ['XX01AB0001', 'Asha']]):
    for c, v in enumerate(row):
        owners.write(r, c, v)

book.save(sys.argv[1])
