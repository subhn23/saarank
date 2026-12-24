import '../data/profile/column_type.dart';

String typeLabel(ColumnType t) => switch (t) {
  ColumnType.integer => 'Whole number',
  ColumnType.decimal => 'Decimal',
  ColumnType.date => 'Date',
  ColumnType.text => 'Text',
  ColumnType.code => 'Code',
  ColumnType.boolean => 'Yes / no',
};

String roleLabel(ColumnRole r) => switch (r) {
  ColumnRole.measure => 'Measure',
  ColumnRole.dimension => 'Category',
  ColumnRole.time => 'Time',
};
