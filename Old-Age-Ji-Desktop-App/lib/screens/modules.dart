import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/perms.dart';
import '../core/store.dart';
import '../core/util.dart';
import '../ui.dart';
import 'forms.dart';
import 'notifications_screen.dart';
import 'reports_screen.dart';
import 'users_screen.dart';
import 'backup_screen.dart';


/// One module of the app (a tile on the phone dashboard, an entry in the Windows sidebar).
class Module {
  final IconData icon;
  final String label;
  final Color color;
  final bool Function() visible;
  final Widget Function() build;
  final bool badge; // pending-approval badge
  const Module(this.icon, this.label, this.color, this.visible, this.build, {this.badge = false});
}

List<Module> allModules() => [
      Module(Icons.people_alt_rounded, 'Residents', const Color(0xFF2F6AE0), () => Perms.canRead(tResident), () => EntityListScreen(spec: specResident)),
      Module(Icons.receipt_long_rounded, 'Health monitoring', const Color(0xFF2EA66B), () => Perms.canRead(tHealth), () => EntityListScreen(spec: specHealth, prefill: {'readDate': dateStr(today())})),
      Module(Icons.inventory_2_rounded, 'Medication and diet', const Color(0xFFF08A24), () => Perms.canRead(tMed), () => EntityListScreen(spec: specMed, prefill: {'dueDate': dateStr(today())})),
      Module(Icons.event_note_rounded, 'Care plan and activities', const Color(0xFF8B6CF0), () => Perms.canRead(tActivity), () => EntityListScreen(spec: specActivity, prefill: {'actDate': dateStr(today())})),
      Module(Icons.assignment_rounded, 'Family visits', const Color(0xFFE5484D), () => Perms.canRead(tVisit), () => EntityListScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      Module(Icons.payments_rounded, 'Fees and billing', const Color(0xFF0EA5C6), () => Perms.canRead(tFee), () => EntityListScreen(spec: specFee, prefill: {'month': dateStr(today())})),
      Module(Icons.build_rounded, 'Staff and shifts', const Color(0xFFF0668F), () => Perms.canRead(tShift), () => EntityListScreen(spec: specShift, prefill: {'dutyDate': dateStr(today())})),

      Module(Icons.apartment_rounded, 'Branches', const Color(0xFF8B6CF0), () => Perms.canRead(tUnit), () => EntityListScreen(spec: specUnit)),
      Module(Icons.notifications_active_rounded, 'Alerts', accentViolet, () => true, () => const NotificationsScreen()),
      Module(Icons.insights_rounded, 'Reports', accentSky, () => Perms.reports, () => const ReportsScreen()),
      Module(Icons.manage_accounts_rounded, 'Users', accentViolet, () => AppState.instance.isAdmin, () => const UsersScreen()),
      Module(Icons.how_to_reg_rounded, 'Approvals', accentPink, () => AppState.instance.isAdmin, () => const UsersScreen(), badge: true),
      Module(Icons.backup_rounded, 'Backup', accentGreen, () => true, () => const BackupScreen()),
    ];

List<Module> visibleModules() => [for (final m in allModules()) if (m.visible()) m];

/// "+" shortcuts. Only what this person's roles may add.
List<(IconData, String, Color, Widget Function())> quickAddItems() => [
      if (Perms.canWrite(tResident)) (Icons.people_alt_rounded, 'Add resident', const Color(0xFF2F6AE0), () => EntityEditScreen(spec: specResident)),
      if (Perms.canWrite(tHealth)) (Icons.receipt_long_rounded, 'Add health reading', const Color(0xFF2EA66B), () => EntityEditScreen(spec: specHealth, prefill: {'readDate': dateStr(today())})),
      if (Perms.canWrite(tMed)) (Icons.inventory_2_rounded, 'Add medication', const Color(0xFFF08A24), () => EntityEditScreen(spec: specMed, prefill: {'dueDate': dateStr(today())})),
      if (Perms.canWrite(tActivity)) (Icons.event_note_rounded, 'Add care activity', const Color(0xFF8B6CF0), () => EntityEditScreen(spec: specActivity, prefill: {'actDate': dateStr(today())})),
      if (Perms.canWrite(tVisit)) (Icons.assignment_rounded, 'Add family visit', const Color(0xFFE5484D), () => EntityEditScreen(spec: specVisit, prefill: {'visitDate': dateStr(today())})),
      if (Perms.canWrite(tFee)) (Icons.payments_rounded, 'Add fee', const Color(0xFF0EA5C6), () => EntityEditScreen(spec: specFee, prefill: {'month': dateStr(today())})),
      if (Perms.canWrite(tShift)) (Icons.build_rounded, 'Add shift', const Color(0xFFF0668F), () => EntityEditScreen(spec: specShift, prefill: {'dutyDate': dateStr(today())})),

    ];
