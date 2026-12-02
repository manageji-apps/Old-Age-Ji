import 'package:flutter/material.dart';

import 'app_state.dart';
import 'db.dart';
import 'perms.dart';
import 'store.dart';
import 'util.dart';
import '../widgets.dart';

// ====================================================================== record types
const tUnit = 'unit'; // branch / department: the scope a person is assigned to
const tResident = 'resident';
const tHealth = 'health';
const tMed = 'med';
const tActivity = 'activity';
const tVisit = 'visit';
const tFee = 'fee';
const tShift = 'shift';
const tAudit = 'audit';
const tSettings = 'settings';
const entityTypes = {tUnit, tResident, tHealth, tMed, tActivity, tVisit, tFee, tShift, tAudit, tSettings};
/// Types where the newest write simply wins (no conflict dialog).
const lastWriterWinsTypes = {tAudit, tSettings};
/// Types that must reach a new device before the records that refer to them.
const syncFirstTypes = {tUnit, tResident, tShift};

// ====================================================================== field model
enum FT { text, multiline, number, money, date, time, choice, ref, multiref, flag, phone, email }

class Fld {
  final String key, label;
  final FT t;
  final List<String> opts;
  final String? ref; // record type this field points to
  final bool req;
  final String? hint;
  final String? def;
  const Fld(this.key, this.label, this.t, {this.opts = const [], this.ref, this.req = false, this.hint, this.def});
}

/// A one-tap workflow button on a record (Approve, Resolve, Check out ...): sets fields and saves.
class RecAction {
  final String label;
  final IconData icon;
  final Set<String>? roles; // null = anyone who may edit the record
  final bool Function(Rec) visible;
  final Map<String, dynamic> Function(Rec) apply;
  final String? confirm;
  const RecAction(this.label, this.icon, this.visible, this.apply, {this.roles, this.confirm});
}

/// Records of another type that point to this one (replies of a ticket, movements of an item ...), shown on the detail screen.
class ChildDef {
  final String type, refKey, label;
  const ChildDef(this.type, this.refKey, this.label);
}

typedef SpecBefore = Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, Rec? existing);
typedef SpecAfter = Future<void> Function(Rec rec);

/// 0 = none, 1 = fine (green), 2 = soon (orange), 3 = overdue / expired (light red).
Color? alertTint(int level) => switch (level) { 3 => const Color(0xFFFFDADA), 2 => const Color(0xFFFFE8CC), 1 => const Color(0xFFDDF3E1), _ => null };
Color alertColor(int level) => switch (level) { 3 => const Color(0xFFE5484D), 2 => const Color(0xFFF08A24), _ => const Color(0xFF2EA66B) };

class Spec {
  final String type, title, plural;
  final IconData icon;
  final Color color;
  final List<Fld> fields;
  final String Function(Rec) titleOf;
  final String Function(Rec) subtitleOf;
  final String? statusKey; // field shown as a coloured chip
  final String? numberPrefix; // e.g. 'TKT' -> TKT-2026-001 in field `no`
  final String? dateKey; // used to sort
  final bool descending;
  final int Function(Rec)? alert; // colour coding of a row (see alertTint)
  final List<RecAction> actions;
  final List<ChildDef> children;
  final SpecBefore? beforeSave;
  final SpecAfter? afterSave;
  final int? alertRecent; // the Alerts screen only lists records of the last N days (history types)
  final String? privType; // (not used by the generated apps)
  final List<Fld> privFields;
  const Spec({
    required this.type, required this.title, required this.plural, required this.icon, required this.color, required this.fields,
    required this.titleOf, required this.subtitleOf, this.statusKey, this.numberPrefix, this.dateKey, this.descending = false,
    this.alert, this.actions = const [], this.children = const [], this.beforeSave, this.afterSave, this.alertRecent, this.privType, this.privFields = const [],
  });

  Fld? field(String k) {
    for (final f in [...fields, ...privFields]) {
      if (f.key == k) return f;
    }
    return null;
  }
}

String _s(Rec r, String k) => r.s(k);

/// 1234567.5 -> "12,34,567.50" (Indian digit grouping).
String money(num v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    var rest = i.substring(0, i.length - 3);
    final g = <String>[];
    while (rest.length > 2) {
      g.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) g.insert(0, rest);
    i = '${g.join(',')},$last3';
  }
  return '${neg ? '-' : ''}$i.${parts[1]}';
}

/// Colour of a status chip.
Color statusColor(String s) {
  const green = {'Active', 'Approved', 'Completed', 'Resolved', 'Closed', 'Done', 'Present', 'Received', 'Valid', 'Delivered', 'Paid', 'Available', 'Verified', 'Passed', 'Fixed'};
  const orange = {'Pending', 'Planned', 'Requested', 'Submitted', 'New', 'Open', 'In progress', 'In Progress', 'On hold', 'On Hold', 'Assigned', 'Waiting', 'Late', 'Half day', 'Draft', 'Scheduled', 'Due soon', 'Low stock'};
  const red = {'Rejected', 'Cancelled', 'Inactive', 'Absent', 'Overdue', 'Expired', 'Breached', 'Urgent', 'Failed', 'Out of stock', 'Suspended'};
  if (green.contains(s)) return const Color(0xFF2E9E5B);
  if (orange.contains(s)) return const Color(0xFFE08A00);
  if (red.contains(s)) return const Color(0xFFD64545);
  return const Color(0xFF3F7FEA);
}

double num_(Rec r, String k) => double.tryParse(r.s(k)) ?? 0;
String _joinNonEmpty(Iterable<String> a, [String sep = ' · ']) => a.where((x) => x.trim().isNotEmpty).join(sep);
int daysTo(String? date) {
  final d = parseDate(date);
  return d == null ? 99999 : d.difference(today()).inDays;
}
/// Light red when the date has passed, orange when it is within [soon] days, green otherwise (0 when there is no date).
int dateAlert(String? date, [int soon = 10]) {
  if (date == null || date.isEmpty) return 0;
  final n = daysTo(date);
  return n < 0 ? 3 : (n <= soon ? 2 : 1);
}

// ====================================================================== choices
const residentMobility = ['Independent', 'Walker', 'Wheelchair', 'Bed-ridden'];
const residentStatus = ['Active', 'Discharged'];
const healthFall = ['No', 'Yes'];
const medStatus = ['Due', 'Given', 'Missed'];
const activityKind = ['Therapy', 'Recreation', 'Routine', 'Outing'];
const visitKind = ['Visit', 'Call', 'Update'];
const feeMode = ['Cash', 'UPI', 'Card', 'Bank transfer', 'Insurance', 'Other'];
const feeStatus = ['Unpaid', 'Part paid', 'Paid'];
const shiftShift = ['Morning', 'Evening', 'Night'];

final specUnit = Spec(
  type: tUnit, title: 'Branch', plural: 'Branches', icon: Icons.apartment_rounded, color: const Color(0xFF8B6CF0),
  fields: const [
    Fld('name', 'Name', FT.text, req: true),
    Fld('code', 'Code', FT.text),
    Fld('address', 'Address / location', FT.multiline),
    Fld('head', 'Head / in-charge', FT.text),
  ],
  titleOf: (r) => _s(r, 'name'), subtitleOf: (r) => _joinNonEmpty([_s(r, 'code'), _s(r, 'head')]),
);

final specResident = Spec(
  type: tResident, title: 'Resident', plural: 'Residents', icon: Icons.people_alt_rounded, color: const Color(0xFF2F6AE0),
  fields: [
    Fld('name', 'Name', FT.text, req: true),
    Fld('age', 'Age', FT.number),
    Fld('conditions', 'Conditions', FT.text),
    Fld('allergies', 'Allergies', FT.text),
    Fld('mobility', 'Mobility', FT.choice, opts: residentMobility, def: 'Independent'),
    Fld('guardian', 'Guardian', FT.text),
    Fld('familyMobile', 'Family mobile', FT.phone),
    Fld('monthlyFee', 'Monthly fee', FT.money),
    Fld('status', 'Status', FT.choice, opts: residentStatus, def: 'Active'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('name')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('age'), r.s('mobility')]),
  statusKey: 'status',
  numberPrefix: 'ELD',
  children: [ChildDef(tHealth, 'residentId', 'Health monitoring'), ChildDef(tMed, 'residentId', 'Medication'), ChildDef(tVisit, 'residentId', 'Family visits')],
);

final specHealth = Spec(
  type: tHealth, title: 'Health reading', plural: 'Health monitoring', icon: Icons.receipt_long_rounded, color: const Color(0xFF2EA66B),
  fields: [
    Fld('residentId', 'Resident', FT.ref, ref: tResident, req: true),
    Fld('readDate', 'Read date', FT.date, req: true),
    Fld('bp', 'Blood pressure', FT.text),
    Fld('sugar', 'Sugar', FT.number),
    Fld('weight', 'Weight', FT.number),
    Fld('fall', 'Fall', FT.choice, opts: healthFall, def: 'No'),
    Fld('note', 'Note', FT.text),
    Fld('nextCheckup', 'Next checkup', FT.date),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('residentName'), fmtDate(r.s('readDate'))]),
  subtitleOf: (r) => _joinNonEmpty([r.s('bp'), r.s('sugar'), r.s('weight')]),
  dateKey: 'readDate',
  descending: true,
  alert: (r) => healthAlert(r),
);

final specMed = Spec(
  type: tMed, title: 'Medication', plural: 'Medication and diet', icon: Icons.inventory_2_rounded, color: const Color(0xFFF08A24),
  fields: [
    Fld('residentId', 'Resident', FT.ref, ref: tResident, req: true),
    Fld('drug', 'Drug', FT.text, req: true),
    Fld('dose', 'Dose', FT.text),
    Fld('schedule', 'Schedule', FT.text),
    Fld('dueDate', 'Due date', FT.date, req: true),
    Fld('diet', 'Diet', FT.text),
    Fld('status', 'Status', FT.choice, opts: medStatus, def: 'Due'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('residentName'), r.s('drug')]),
  subtitleOf: (r) => _joinNonEmpty([r.s('dose'), r.s('schedule'), r.s('status')]),
  statusKey: 'status',
  dateKey: 'dueDate',
  descending: true,
  alert: (r) => medAlert(r),
  actions: [
      RecAction('Given', Icons.medication_rounded, (r) => r.s('status') == 'Due', (r) => {'status': 'Given'}, ),
    ],
);

final specActivity = Spec(
  type: tActivity, title: 'Care activity', plural: 'Care plan and activities', icon: Icons.event_note_rounded, color: const Color(0xFF8B6CF0),
  fields: [
    Fld('residentId', 'Resident', FT.ref, ref: tResident, req: true),
    Fld('actDate', 'Act date', FT.date, req: true),
    Fld('activity', 'Activity', FT.text),
    Fld('kind', 'Kind', FT.choice, opts: activityKind, def: 'Routine'),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('residentName'), r.s('activity')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('actDate')), r.s('kind'), r.s('note')]),
  dateKey: 'actDate',
  descending: true,
);

final specVisit = Spec(
  type: tVisit, title: 'Family visit', plural: 'Family visits', icon: Icons.assignment_rounded, color: const Color(0xFFE5484D),
  fields: [
    Fld('residentId', 'Resident', FT.ref, ref: tResident, req: true),
    Fld('visitDate', 'Visit date', FT.date, req: true),
    Fld('visitor', 'Visitor', FT.text),
    Fld('kind', 'Kind', FT.choice, opts: visitKind, def: 'Visit'),
    Fld('note', 'Note', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('residentName'), r.s('visitor')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('visitDate')), r.s('kind'), r.s('note')]),
  dateKey: 'visitDate',
  descending: true,
);

final specFee = Spec(
  type: tFee, title: 'Fee', plural: 'Fees and billing', icon: Icons.payments_rounded, color: const Color(0xFF0EA5C6),
  fields: [
    Fld('residentId', 'Resident', FT.ref, ref: tResident, req: true),
    Fld('month', 'Month', FT.date, req: true),
    Fld('fee', 'Fee', FT.money),
    Fld('extras', 'Extras', FT.money),
    Fld('total', 'Total', FT.money),
    Fld('paid', 'Paid', FT.money),
    Fld('balance', 'Balance', FT.money),
    Fld('mode', 'Mode', FT.choice, opts: feeMode, def: 'Cash'),
    Fld('status', 'Status', FT.choice, opts: feeStatus, def: 'Unpaid'),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('no'), r.s('residentName')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('month')), (r.s('fee').isEmpty ? '' : money(num_(r, 'fee'))), (r.s('extras').isEmpty ? '' : money(num_(r, 'extras')))]),
  statusKey: 'status',
  numberPrefix: 'ORC',
  dateKey: 'month',
  descending: true,
  alert: (r) => feeAlert(r),
  beforeSave: feeBefore,
);

final specShift = Spec(
  type: tShift, title: 'Shift', plural: 'Staff and shifts', icon: Icons.build_rounded, color: const Color(0xFFF0668F),
  fields: [
    Fld('staff', 'Staff', FT.text, req: true),
    Fld('dutyDate', 'Duty date', FT.date, req: true),
    Fld('shift', 'Shift', FT.choice, opts: shiftShift, def: 'Morning'),
    Fld('log', 'Log', FT.text),
    Fld('unitId', 'Branch', FT.ref, ref: tUnit),
  ],
  titleOf: (r) => _joinNonEmpty([r.s('staff')]),
  subtitleOf: (r) => _joinNonEmpty([fmtDate(r.s('dutyDate')), r.s('shift'), r.s('log')]),
  dateKey: 'dutyDate',
  descending: true,
);

final Map<String, Spec> specs = {
  tUnit: specUnit,
  tResident: specResident,
  tHealth: specHealth,
  tMed: specMed,
  tActivity: specActivity,
  tVisit: specVisit,
  tFee: specFee,
  tShift: specShift,
};

/// Choices a person may pick (approvals can only be given by the right roles; the spreadsheet script refuses them from anyone else).
List<String> domainOptions(Spec spec, Fld f, Map<String, dynamic> v) {
  return f.opts;
}

/// Called when a field changes in a form (dependent choices).
void domainOnChange(Spec spec, String key, Map<String, dynamic> v) {
}

void _say(String m) {
  final c = navKey.currentContext;
  if (c != null) toast(c, m);
}

double _r2(double v) => double.parse(v.toStringAsFixed(2));

double _nv(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;


int healthAlert(Rec r) => r.s('fall') == 'Yes' ? 3 : dateAlert(r.s('nextCheckup'), 7);

int medAlert(Rec r) {
  if ({'Given'}.contains(r.s('status'))) return 1;
  return dateAlert(r.s('dueDate'), 0);
}

int feeAlert(Rec r) {
  if ({'Paid'}.contains(r.s('status'))) return 1;
  if (num_(r, 'balance') <= 0.5) return 1;
  return dateAlert(r.s('month'), 0);
}

Map<String, dynamic> _calcFee(Map<String, dynamic> d) {
  d['total'] = double.parse((_nv(d['fee'])+_nv(d['extras'])).toStringAsFixed(2));
  d['balance'] = double.parse((_nv(d['total'])-_nv(d['paid'])).toStringAsFixed(2));
  return d;
}

Future<Map<String, dynamic>?> feeBefore(Map<String, dynamic> data, Rec? existing) async {
  final d = data;
  _calcFee(d);
  d['status'] = _nv(d['balance']) <= 0.5 ? 'Paid' : (_nv(d['paid']) > 0 ? 'Part paid' : 'Unpaid');
  return d;
}