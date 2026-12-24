import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saarank/core/chart_spec.dart';
import 'package:saarank/data/profile/column_type.dart';
import 'package:saarank/interpret/interpreter.dart';
import 'package:saarank/interpret/lexicon.dart';

const columns = [
  ('order_id', ColumnType.integer),
  ('order_date', ColumnType.date),
  ('region', ColumnType.text),
  ('city', ColumnType.text),
  ('product', ColumnType.text),
  ('category', ColumnType.text),
  ('salesperson', ColumnType.text),
  ('quantity', ColumnType.integer),
  ('unit_price', ColumnType.decimal),
  ('sales_amt', ColumnType.integer),
  ('status', ColumnType.text),
];

const values = <String, List<Object>>{
  'region': ['East', 'West', 'North', 'South'],
  'city': ['Raipur', 'Cuttack', 'नागपुर'],
  'status': ['Paid', 'Due', 'Returned'],
  'category': ['Steel', 'Cement'],
};

/// A short form of a chart: `kind agg(value) by group [filters] top`.
String brief(ChartSpec s) {
  final m = s.measures.single;
  final d = s.dimension;
  return [
    s.kind.name,
    '${m.agg.name}(${m.column ?? ''})',
    if (d != null)
      'by ${d.column}${d.grain == null ? '' : '/${d.grain!.name}'}',
    for (final f in s.filters)
      switch (f) {
        EqualsFilter() => '[${f.column}=${f.value}]',
        PeriodFilter() => '[${f.period.name}]',
        InFilter() => '[${f.column} in ${f.values}]',
      },
    if (s.limit != null)
      '${s.ascending ? 'bottom' : 'top'}${s.limit}'
    else if (s.ascending)
      'ascending',
  ].join(' ');
}

const answered = {
  // English
  'total sales by region': 'bar sum(sales_amt) by region',
  'Show me sales by region last month':
      'bar sum(sales_amt) by region [lastMonth]',
  'total sales': 'scorecard sum(sales_amt)',
  'average unit price by category': 'bar avg(unit_price) by category',
  'how many orders by status': 'bar count() by status',
  'count of orders this year': 'scorecard count() [thisYear]',
  'monthly sales trend': 'line sum(sales_amt) by order_date/month',
  'sales by month': 'line sum(sales_amt) by order_date/month',
  'daily quantity': 'line sum(quantity) by order_date/day',
  'quarterly revenue': 'line sum(sales_amt) by order_date/quarter',
  'top 5 cities by sales': 'bar sum(sales_amt) by city top5',
  'bottom 3 products': 'bar sum(sales_amt) by product bottom3',
  'sales share by category': 'pie sum(sales_amt) by category',
  'sales in East': 'scorecard sum(sales_amt) [region=East]',
  'sales by city in North region': 'bar sum(sales_amt) by city [region=North]',
  'paid sales by salesperson':
      'bar sum(sales_amt) by salesperson [status=Paid]',
  'maximum unit price': 'scorecard max(unit_price)',
  'table of quantity by product': 'table sum(quantity) by product',
  'slaes by regoin': 'bar sum(sales_amt) by region',
  'quantity sold per product': 'bar sum(quantity) by product',
  'due amount by city': 'bar sum(sales_amt) by city [status=Due]',
  'how are sales doing month by month':
      'line sum(sales_amt) by order_date/month',
  // Romanised Hindi and mixed
  'kis shahar mein sabse zyada bikri hui': 'bar sum(sales_amt) by city',
  'is mahine kitne order aaye': 'scorecard count() [thisMonth]',
  'हर क्षेत्र की कुल बिक्री बताइए': 'bar sum(sales_amt) by region',
  'pichle mahine ki region wise bikri':
      'bar sum(sales_amt) by region [lastMonth]',
  'region ke hisab se total sales dikhao': 'bar sum(sales_amt) by region',
  'is saal ki kul bikri': 'scorecard sum(sales_amt) [thisYear]',
  'shahar wise sales batao': 'bar sum(sales_amt) by city',
  'sabse zyada sales wale 5 city': null,
  'top 10 product ki bikri': 'bar sum(sales_amt) by product top10',
  'East mein kitni sales hui': 'scorecard sum(sales_amt) [region=East]',
  'kitne order hue is mahine': 'scorecard count() [thisMonth]',
  'har mahine ki matra': 'line sum(quantity) by order_date/month',
  'category ka ausat daam': 'bar avg(unit_price) by category',
  'sabse kam bikri wale shahar': 'bar sum(sales_amt) by city ascending',
  'Raipur ki pichle saal ki bikri':
      'scorecard sum(sales_amt) [city=Raipur] [lastYear]',
  // Devanagari
  'क्षेत्र के अनुसार कुल बिक्री': 'bar sum(sales_amt) by region',
  'पिछले महीने की बिक्री': 'scorecard sum(sales_amt) [lastMonth]',
  'शहर वार औसत कीमत': 'bar avg(unit_price) by city',
  'इस साल की मासिक बिक्री दिखाओ':
      'line sum(sales_amt) by order_date/month [thisYear]',
  'सबसे ज़्यादा बिक्री वाले उत्पाद': 'bar sum(sales_amt) by product',
  'नागपुर में कितने ऑर्डर': 'scorecard count() [city=नागपुर]',
  'श्रेणी के हिसाब से बिक्री का हिस्सा': 'pie sum(sales_amt) by category',
};

/// Questions that must not be answered as if understood.
const unsure = [
  'why did sales fall',
  'sales in March',
  'sales in 2025',
  'sales yesterday',
  'kal ki bikri',
  'sales except East',
  'East ke alawa bikri',
  'compare East and West',
  'sales by region and city',
  'profit by region',
  'weather tomorrow',
  'पिछले हफ्ते की बिक्री',
  'sales above 5000',
  'aaj ki bikri',
  'sales not paid',
  'difference between this month and last month',
  'less than 10 quantity orders',
  'growth over last year',
];

void main() {
  final lexicon = Lexicon.parse(
    File('assets/lang/words.json').readAsStringSync(),
  );
  final interpreter = Interpreter(lexicon, columns, values);

  for (final MapEntry(:key, :value) in answered.entries) {
    if (value == null) continue;
    test(key, () {
      final r = interpreter.interpret(key);
      expect(r.unknown, isEmpty);
      expect(r.problem, isNull);
      expect([for (final s in r.specs) brief(s)], [value]);
    });
  }

  for (final question in unsure) {
    test('unsure: $question', () {
      expect(interpreter.interpret(question).isSure, isFalse);
    });
  }

  test('a word matching two columns gives a choice', () {
    final r = Interpreter(lexicon, const [
      ('net_amount', ColumnType.integer),
      ('tax_amount', ColumnType.integer),
      ('region', ColumnType.text),
    ], const {}).interpret('amount by region');
    expect(r.isSure, isFalse);
    expect(
      [for (final s in r.specs) brief(s)],
      ['bar sum(net_amount) by region', 'bar sum(tax_amount) by region'],
    );
  });
}
