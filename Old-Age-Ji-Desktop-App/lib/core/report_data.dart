import 'db.dart';
import 'store.dart';
import 'util.dart';

class ReportTable {
  final String title;
  final List<String> headers;
  final List<List<String>> rows;
  final List<String> notes;
  ReportTable(this.title, this.headers, this.rows, {this.notes = const []});
}

class DateRange {
  final DateTime from, to; // inclusive
  const DateRange(this.from, this.to);
  bool has(String? s) {
    final d = parseDate(s);
    return d != null && !d.isBefore(from) && !d.isAfter(to);
  }

  String get label => '${fmtDate(dateStr(from))} to ${fmtDate(dateStr(to))}';
}

String _n(num v) => v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
String d(Rec x, String k) => x.s(k).isEmpty ? '' : fmtDate(x.s(k));

/// The reports of the requirements document. Every figure is calculated from the recorded data, not typed in.
const reportNames = ['Residents', 'Residents by status', 'Health monitoring', 'Overdue health monitoring', 'Medication and diet', 'Medication and diet by status', 'Overdue medication and diet', 'Care plan and activities', 'Family visits', 'Fees and billing', 'Fees and billing by status', 'Fees and billing by mode', 'Overdue fees and billing', 'Staff and shifts'];

Future<ReportTable> buildReport(String name, DateRange r) async {
  switch (name) {
    case 'Residents':
      final rows = [for (final x in await Store.sorted(tResident)) if (true) [x.s('no'), x.s('name'), x.s('age'), x.s('conditions'), x.s('allergies'), x.s('mobility'), x.s('guardian')]];
      return ReportTable(name, ['No', 'Name', 'Age', 'Conditions', 'Allergies', 'Mobility', 'Guardian'], rows, notes: []);
    case 'Residents by status':
      final rs = [for (final x in await Store.list(tResident)) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Health monitoring':
      final rows = [for (final x in await Store.sorted(tHealth)) if (r.has(x.s('readDate'))) [x.s('residentName'), d(x, 'readDate'), x.s('bp'), x.s('sugar'), x.s('weight'), x.s('fall')]];
      return ReportTable(name, ['Resident', 'Read date', 'Blood pressure', 'Sugar', 'Weight', 'Fall'], rows, notes: []);
    case 'Overdue health monitoring':
      final rows = [for (final x in await Store.sorted(tHealth)) if (r.has(x.s('readDate')) && (healthAlert(x) == 3)) [x.s('residentName'), d(x, 'readDate'), x.s('bp'), x.s('sugar'), x.s('weight'), x.s('fall')]];
      return ReportTable(name, ['Resident', 'Read date', 'Blood pressure', 'Sugar', 'Weight', 'Fall'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Medication and diet':
      final rows = [for (final x in await Store.sorted(tMed)) if (r.has(x.s('dueDate'))) [x.s('residentName'), x.s('drug'), x.s('dose'), x.s('schedule'), d(x, 'dueDate'), x.s('diet')]];
      return ReportTable(name, ['Resident', 'Drug', 'Dose', 'Schedule', 'Due date', 'Diet'], rows, notes: []);
    case 'Medication and diet by status':
      final rs = [for (final x in await Store.list(tMed)) if (r.has(x.s('dueDate'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Overdue medication and diet':
      final rows = [for (final x in await Store.sorted(tMed)) if (r.has(x.s('dueDate')) && (medAlert(x) == 3)) [x.s('residentName'), x.s('drug'), x.s('dose'), x.s('schedule'), d(x, 'dueDate'), x.s('diet')]];
      return ReportTable(name, ['Resident', 'Drug', 'Dose', 'Schedule', 'Due date', 'Diet'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Care plan and activities':
      final rows = [for (final x in await Store.sorted(tActivity)) if (r.has(x.s('actDate'))) [x.s('residentName'), d(x, 'actDate'), x.s('activity'), x.s('kind'), x.s('note')]];
      return ReportTable(name, ['Resident', 'Act date', 'Activity', 'Kind', 'Note'], rows, notes: []);
    case 'Family visits':
      final rows = [for (final x in await Store.sorted(tVisit)) if (r.has(x.s('visitDate'))) [x.s('residentName'), d(x, 'visitDate'), x.s('visitor'), x.s('kind'), x.s('note')]];
      return ReportTable(name, ['Resident', 'Visit date', 'Visitor', 'Kind', 'Note'], rows, notes: []);
    case 'Fees and billing':
      final rows = [for (final x in await Store.sorted(tFee)) if (r.has(x.s('month'))) [x.s('no'), x.s('residentName'), d(x, 'month'), x.s('fee'), x.s('extras'), x.s('total'), x.s('paid')]];
      return ReportTable(name, ['No', 'Resident', 'Month', 'Fee', 'Extras', 'Total', 'Paid'], rows, notes: []);
    case 'Fees and billing by status':
      final rs = [for (final x in await Store.list(tFee)) if (r.has(x.s('month'))) x];
      final by = <String, int>{};
      for (final x in rs) {
        final k = x.s('status').isEmpty ? '(none)' : x.s('status');
        by[k] = (by[k] ?? 0) + 1;
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value}']];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Status', 'Count'], rows, notes: [r.label]);
    case 'Fees and billing by mode':
      final rs = [for (final x in await Store.list(tFee)) if (r.has(x.s('month'))) x];
      final by = <String, List<Rec>>{};
      for (final x in rs) {
        by.putIfAbsent(x.s('mode').isEmpty ? '(none)' : x.s('mode'), () => []).add(x);
      }
      final rows = [for (final e in by.entries) [e.key, '${e.value.length}', _n(e.value.fold<double>(0, (a, x) => a + (double.tryParse(x.s('total')) ?? 0)))]];
      rows.sort((a, b) => a[0].compareTo(b[0]));
      return ReportTable(name, ['Mode', 'Count', 'Total'], rows, notes: [r.label]);
    case 'Overdue fees and billing':
      final rows = [for (final x in await Store.sorted(tFee)) if (r.has(x.s('month')) && (feeAlert(x) == 3)) [x.s('no'), x.s('residentName'), d(x, 'month'), x.s('fee'), x.s('extras'), x.s('total'), x.s('paid')]];
      return ReportTable(name, ['No', 'Resident', 'Month', 'Fee', 'Extras', 'Total', 'Paid'], rows, notes: ['Records whose date has passed and which are not finished.']);
    case 'Staff and shifts':
      final rows = [for (final x in await Store.sorted(tShift)) if (r.has(x.s('dutyDate'))) [x.s('staff'), d(x, 'dutyDate'), x.s('shift'), x.s('log')]];
      return ReportTable(name, ['Staff', 'Duty date', 'Shift', 'Log'], rows, notes: []);
  }
  return ReportTable(name, ['Report'], const [], notes: ['Unknown report']);
}
