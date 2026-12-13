import 'package:agentivity_sdk/agentivity_sdk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a day is read as that day and written back the same', () {
    final day = DataTableDates.readDay('2026-12-13')!;
    expect([day.year, day.month, day.day], [2026, 12, 13]);
    expect(DataTableDates.writeDay(day), '2026-12-13');
  });

  test('what is not a day is refused', () {
    expect(DataTableDates.readDay('13/12/2026'), isNull);
    expect(DataTableDates.readDay('2026-02-30'), isNull);
    expect(DataTableDates.readDay(null), isNull);
  });

  test('an instant is read as the moment it is and written in UTC', () {
    final instant = DataTableDates.readInstant('2026-12-13T16:30:00+01:00')!;
    expect(DataTableDates.writeInstant(instant), '2026-12-13T15:30:00.000Z');
    expect(DataTableDates.readInstant('soon'), isNull);
  });

  test('the column types Date and DateTime are read and written by their names', () {
    expect(WorkflowDataTableColumnType.parse('Date'), WorkflowDataTableColumnType.date);
    expect(WorkflowDataTableColumnType.parse('DateTime'), WorkflowDataTableColumnType.dateTime);
    expect(WorkflowDataTableColumnType.dateTime.wireName, 'DateTime');
  });
}
