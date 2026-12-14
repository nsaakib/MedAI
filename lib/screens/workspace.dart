import '../localization.dart';

import 'package:flutter/material.dart';
import '../services/dose_tracking.dart';

import 'dart:convert';

import 'package:flutter/services.dart';

import '../design.dart';
import 'sos_live.dart';
import '../models.dart';
import 'schedule_home.dart';
import 'medicine_setup.dart';
import 'blood_live.dart';

/// Which medicine list Home last gave missing meal alarms to.
String? _alarmsCheckedFor;

class SyncStatus extends StatelessWidget {
  const SyncStatus({super.key});
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    return Tile(
      color: s.conflict ? const Color(0xFFFFF7E8) : soft,
      padding: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                s.syncing
                    ? Icons.sync
                    : s.pendingEvent != null || s.uploads.isNotEmpty
                    ? Icons.cloud_upload_outlined
                    : Icons.cloud_done_outlined,
                color: blue,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: small(
                  tr(
                    s.conflict
                        ? 'Sync conflict needs your review'
                        : s.syncing
                        ? 'Syncing securely…'
                        : s.error ??
                              (s.pendingEvent != null || s.uploads.isNotEmpty
                                  ? 'Changes saved locally · waiting to sync'
                                  : 'All changes synced'),
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Sync now'),
                onPressed: s.syncing ? null : () => s.sync(),
                icon: const Icon(Icons.refresh, color: blue, size: 19),
              ),
            ],
          ),
          if (s.needsSignIn)
            TextButton(
              onPressed: () => go(c, 'login'),
              child: Text(tr('Sign in again')),
            ),
          if (s.conflict)
            TextButton(
              onPressed: () => showDialog<void>(
                context: c,
                builder: (d) => AlertDialog(
                  title: Text(tr('Reload the server record?')),
                  content: Text(
                    tr(
                      'This replaces unsynced profile, medicine and measurement edits on this device with the server version. Copy any changes you need before continuing. Uploaded documents are kept.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: Text(tr('Keep local data')),
                    ),
                    TextButton(
                      onPressed: () async {
                        Navigator.pop(d);
                        try {
                          await s.reloadServer();
                        } catch (e) {
                          if (c.mounted)
                            message(
                              c,
                              tr('Could not reload'),
                              tr(e.toString()),
                            );
                        }
                      },
                      child: Text(tr('Reload server record')),
                    ),
                  ],
                ),
              ),
              child: Text(tr('Resolve conflict')),
            ),
        ],
      ),
    );
  }
}

class HomeLive extends StatelessWidget {
  const HomeLive({super.key});

  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    final check =
        '${s.userId}:${s.medicines.map((m) => '${m.id}${m.verified}').join(',')}';
    if (s.userId != null && _alarmsCheckedFor != check) {
      _alarmsCheckedFor = check;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => backfillMealReminders(s).catchError((Object _) => 0),
      );
    }
    return AppFrame(
      title: () {
        final hour = DateTime.now().hour;
        final greeting = tr(
          hour >= 5 && hour < 12
              ? 'Good morning'
              : hour >= 12 && hour < 17
              ? 'Good afternoon'
              : hour >= 17 && hour < 22
              ? 'Good evening'
              : 'Hello',
        );
        final first = s.name.trim().split(' ').first;
        return first.isEmpty ? greeting : '$greeting, $first';
      }(),
      subtitle: () {
        final day = s.notification.dayNow(s.timezone);
        final verified = {
          for (final m in s.medicines)
            if (m.verified) m.id,
        };
        final times = {
          for (final r in s.reminders)
            if (verified.contains(r['medicine_id']) &&
                activeScheduledDose(r, day))
              '${r['hour']}:${r['minute']}',
        }.length;
        return times == 0
            ? tr('Your medication plan and daily schedule.')
            : tr(
                '{value} medicine times today',
              ).replaceAll('{value}', digits(times));
      }(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.syncing ||
              s.conflict ||
              s.error != null ||
              s.pendingEvent != null)
            const SyncStatus(),

          // Emergency help stays first so it is visible without scrolling.
          const EmergencySosEntry(),
          const BloodHomeCard(),
          const MedicineHomeSections(),
        ],
      ),
    );
  }
}

class ProfileLive extends StatefulWidget {
  const ProfileLive({super.key});
  @override
  State<ProfileLive> createState() => _ProfileLiveState();
}

class _ProfileLiveState extends State<ProfileLive> {
  final form = GlobalKey<FormState>();
  bool busy = false, editing = false;
  String? name, phone, allergies;
  @override
  Widget build(BuildContext c) {
    final s = Scope.of(c);
    Widget row(String title, String sub, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: const Color(0xFFF5F8FF),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(title),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: navy,
                          ),
                        ),
                        Text(
                          tr(sub),
                          style: const TextStyle(fontSize: 15, color: ink2),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: ink2, size: 26),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return AppFrame(
      back: true,
      title: tr('Profile'),
      tab: 4,
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF285BFF), Color(0xFF12B4F9)],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      s.name.trim().isEmpty
                          ? '?'
                          : s.name.trim().characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: blue,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.name.isEmpty ? tr('Your name') : s.name,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          s.phone.isEmpty ? s.email : digits(s.phone),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      shape: const StadiumBorder(),
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF145AE0),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => setState(() => editing = !editing),
                    child: Text(
                      tr(editing ? 'Close' : 'Change'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE6EDFF), width: 1.5),
              ),
              child: ValueListenableBuilder<double>(
                valueListenable: UiLanguage.textSize,
                builder: (context, size, _) {
                  final chosen = UiLanguage.textSizes.indexOf(size).clamp(0, 2);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr('Text size'),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: navy,
                        ),
                      ),
                      gap(10),
                      MediaQuery.withNoTextScaling(
                        child: Row(
                          children: [
                            for (final (i, label) in const [
                              'Small',
                              'Medium',
                              'Large',
                            ].indexed) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: chosen == i,
                                  label: tr(
                                    '{value} text',
                                  ).replaceAll('{value}', tr(label)),
                                  child: Material(
                                    color: chosen == i ? navy : Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: chosen == i
                                          ? BorderSide.none
                                          : const BorderSide(
                                              color: Color(0xFFCFDBFF),
                                              width: 1.5,
                                            ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () async {
                                        try {
                                          await UiLanguage.saveTextSize(
                                            UiLanguage.textSizes[i],
                                          );
                                        } catch (_) {}
                                      },
                                      child: SizedBox(
                                        height: 56,
                                        child: Center(
                                          child: ExcludeSemantics(
                                            child: Text(
                                              'অ',
                                              style: TextStyle(
                                                fontSize: 18.0 + 4 * i,
                                                fontWeight: FontWeight.w700,
                                                color: chosen == i
                                                    ? Colors.white
                                                    : navy,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      gap(10),
                      Text(
                        tr('Time for your medicine'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: navy,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  for (final (i, (code, label)) in const [
                    ('bn', 'বাংলা'),
                    ('en', 'English'),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          backgroundColor:
                              UiLanguage.locale.value.languageCode == code
                              ? navy
                              : Colors.white,
                          foregroundColor:
                              UiLanguage.locale.value.languageCode == code
                              ? Colors.white
                              : navy,
                          side: UiLanguage.locale.value.languageCode == code
                              ? null
                              : const BorderSide(
                                  color: Color(0xFFCFDBFF),
                                  width: 1.5,
                                ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        onPressed: () async {
                          try {
                            await s.setLanguage(code);
                          } catch (_) {
                            if (c.mounted)
                              message(
                                c,
                                tr('Could not save'),
                                tr('Check available storage and try again.'),
                              );
                          }
                        },
                        child: Text(
                          label,
                          semanticsLabel: '${tr('App language')}: $label',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (editing || s.name.isEmpty) ...[
              Tile(
                child: Column(
                  children: [
                    const Bubble(Icons.person_outline, size: 60),
                    gap(18),
                    TextFormField(
                      initialValue: s.name,
                      decoration: InputDecoration(labelText: tr('Full name')),
                      onSaved: (v) => name = v,
                      validator: (v) =>
                          tr(v == null || v.trim().isEmpty ? 'Required' : null),
                    ),
                    gap(12),
                    TextFormField(
                      initialValue: s.phone,
                      decoration: InputDecoration(labelText: tr('Phone')),
                      onSaved: (v) => phone = v,
                    ),
                    gap(12),
                    TextFormField(
                      initialValue: s.allergies,
                      decoration: InputDecoration(
                        labelText: tr(
                          'Known allergies (leave blank if not recorded)',
                        ),
                      ),
                      onSaved: (v) => allergies = v,
                      maxLines: 3,
                    ),
                    gap(12),
                    small(tr(s.email)),
                  ],
                ),
              ),
              ActionButton(
                tr('Save Profile'),
                onTap: busy
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        form.currentState!.save();
                        setState(() => busy = true);
                        s.name = name!.trim();
                        s.phone = phone ?? '';
                        s.allergies = allergies ?? '';
                        try {
                          await s.commit();
                          if (c.mounted)
                            message(
                              c,
                              tr('Profile saved'),
                              tr(
                                'Saved encrypted on this device and queued for sync.',
                              ),
                            );
                        } catch (e) {
                          if (c.mounted)
                            message(c, tr('Could not save'), tr(e.toString()));
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
              ),
            ],
            gap(4),
            row(
              'Personal details and papers',
              'Emergency contact, blood group, private files',
              () => go(c, 'private-profile'),
            ),
            row(
              'Care team requests',
              'Sent requests and replies',
              () => go(c, 'cases'),
            ),
            row(
              'Alarms and meal times',
              'Set when medicines ring together',
              () => go(c, 'reminders'),
            ),
            row('Copy my record', 'All your information in one file', () async {
              await Clipboard.setData(
                ClipboardData(text: jsonEncode(s.snapshot)),
              );
              if (c.mounted)
                message(
                  c,
                  tr('Copied'),
                  tr(
                    'Your record was copied to the device clipboard. Paste it only into a location you trust.',
                  ),
                );
            }),
            if (s.syncing ||
                s.conflict ||
                s.error != null ||
                s.pendingEvent != null)
              const SyncStatus()
            else
              Material(
                color: const Color(0xFFE9FAF4),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => s.sync(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.cloud_done_outlined,
                          color: Color(0xFF0A6B51),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr('Everything is synced · Sync now'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF0A6B51),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            gap(15),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
                foregroundColor: const Color(0xFFA3141A),
                side: const BorderSide(color: Color(0xFFF3B7B9), width: 1.5),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: () => showDialog<void>(
                context: c,
                builder: (d) => AlertDialog(
                  title: Text(tr('Sign out?')),
                  content: Text(
                    tr(
                      s.pendingEvent != null || s.uploads.isNotEmpty
                          ? 'Some changes have not synced. They stay encrypted on this device and can sync when you sign in again.'
                          : 'Your encrypted local record is retained for your next sign-in.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(d),
                      child: Text(tr('Cancel')),
                    ),
                    TextButton(
                      onPressed: () async {
                        Navigator.pop(d);
                        try {
                          await s.logout();
                          if (c.mounted)
                            Navigator.of(
                              c,
                            ).pushNamedAndRemoveUntil('/welcome', (_) => false);
                        } catch (e) {
                          if (c.mounted)
                            message(
                              c,
                              tr('Could not sign out'),
                              tr(e.toString()),
                            );
                        }
                      },
                      child: Text(tr('Sign out')),
                    ),
                  ],
                ),
              ),
              child: Text(
                tr('Sign out'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ServiceStatusLive extends StatelessWidget {
  const ServiceStatusLive({super.key});
  @override
  Widget build(BuildContext c) => AppFrame(
    back: true,
    title: tr('Connected Services'),
    subtitle: tr('Available care features'),
    child: Column(
      children: [
        rowTile(
          Icons.description_outlined,
          tr('Document review'),
          tr('Capture an image and enter verified medicine details.'),
          () => go(c, 'add'),
        ),
        rowTile(
          Icons.monitor_heart_outlined,
          tr('Health measurements'),
          tr('Record readings from your own measurement devices.'),
          () => go(c, 'health'),
        ),
        rowTile(
          Icons.people_outline,
          tr('Request a clinician review'),
          tr('Share selected records with your care team.'),
          () => go(c, 'handoff'),
        ),
        note(
          tr(
            'Use AI Chat to find relevant doctors or ask about your saved records. This app does not diagnose or monitor emergencies.',
          ),
          color: blue,
        ),
      ],
    ),
  );
}
