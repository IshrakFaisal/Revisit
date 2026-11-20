import 'dart:convert';

import 'bookmark.dart';

typedef ReminderClock = DateTime Function();
const reservationLease = Duration(minutes: 5);

enum ReminderReason {
  eligible,
  invalidEvent,
  staleEvent,
  duplicateEvent,
  disabled,
  paused,
  pendingDelivery,
  globalCooldown,
  wrongContext,
  completed,
  snoozed,
  itemCooldown,
  lowerPriority,
  empty,
  storageBusy,
  extensionUpdateRequired;

  String get code =>
      this == extensionUpdateRequired ? 'extension_update_required' : name;
}

enum DeliveryOutcome { submitted, failed, unknown }

final _arrivalId = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

enum DisplayReceiptOutcome { displayed, failed }

final class DisplayReceipt {
  const DisplayReceipt._(
    this.version,
    this.eventId,
    this.visitId,
    this.outcome,
  );
  final int version;
  final String eventId, visitId;
  final DisplayReceiptOutcome outcome;

  // The native wire discriminator becomes the method-channel method name.
  static DisplayReceipt? parse(Map data) {
    if (data.length != 4) return null;
    final version = data['version'];
    final eventId = data['eventId'];
    final visitId = data['visitId'];
    if (version is! int ||
        version != 1 ||
        eventId is! String ||
        eventId.length != 36 ||
        !_arrivalId.hasMatch(eventId) ||
        visitId is! String ||
        visitId.length != 36 ||
        !_arrivalId.hasMatch(visitId)) {
      return null;
    }
    final outcome = switch (data['outcome']) {
      'displayed' => DisplayReceiptOutcome.displayed,
      'failed' => DisplayReceiptOutcome.failed,
      _ => null,
    };
    return outcome == null
        ? null
        : DisplayReceipt._(version, eventId, visitId, outcome);
  }
}

final class ContextArrival {
  ContextArrival._(
    this.context,
    this.eventId,
    this.visitId,
    this.occurredAt,
    this.receiptProtocol,
  );
  final TriggerContext context;
  final String eventId, visitId;
  final DateTime occurredAt;
  final int? receiptProtocol;
  bool get supportsDisplayReceipts => (receiptProtocol ?? 0) >= 1;
  // Authorization and dwell qualification come from the trusted adapter, never
  // from fields claimed by the message itself.
  static ContextArrival? parse(
    Object? value, {
    required bool authorized,
    required bool qualifyingArrival,
  }) {
    if (!authorized || !qualifyingArrival || value is! Map<String, dynamic>) {
      return null;
    }
    try {
      final hasReceiptProtocol = value.containsKey('receiptProtocol');
      final receiptProtocol = value['receiptProtocol'];
      if (utf8.encode(jsonEncode(value)).length > 4096 ||
          value.length != (hasReceiptProtocol ? 6 : 5) ||
          (hasReceiptProtocol && receiptProtocol is! int) ||
          (value['version'] != 1 && value['version'] != 2)) {
        return null;
      }
      final target = value['target'];
      if (value['version'] == 2 && target == 'github') return null;
      final id = value['eventId'];
      final visit = value['visitId'];
      final time = value['occurredAt'];
      final context = TriggerContext.values.where(
        (value) => value.name == target,
      );
      if (context.length != 1 ||
          id is! String ||
          visit is! String ||
          !_arrivalId.hasMatch(id) ||
          !_arrivalId.hasMatch(visit) ||
          time is! int) {
        return null;
      }
      return ContextArrival._(
        context.single,
        id,
        visit,
        DateTime.fromMillisecondsSinceEpoch(time, isUtc: true),
        receiptProtocol as int?,
      );
    } catch (_) {
      return null;
    }
  }

  bool fresh(DateTime now) =>
      !occurredAt.isBefore(now.subtract(const Duration(seconds: 30))) &&
      !occurredAt.isAfter(now.add(const Duration(seconds: 5)));
}

final class ReminderState {
  const ReminderState({
    this.enabled = true,
    this.pausedUntil,
    this.lastAttemptAt,
    this.pending = false,
    this.eventIds = const {},
    this.visitIds = const {},
  });
  final bool enabled, pending;
  final DateTime? pausedUntil, lastAttemptAt;
  final Set<String> eventIds, visitIds;
}

final class ReminderDecision {
  ReminderDecision(
    this.reason, {
    this.bookmark,
    Map<int, ReminderReason> reasons = const {},
  }) : reasons = Map.unmodifiable(reasons);
  final ReminderReason reason;
  final Bookmark? bookmark;
  final Map<int, ReminderReason> reasons;
}

ReminderDecision evaluateReminder(
  List<Bookmark> bookmarks,
  ContextArrival? event,
  ReminderState state,
  DateTime now,
) {
  if (event == null) return ReminderDecision(ReminderReason.invalidEvent);
  if (!event.fresh(now)) return ReminderDecision(ReminderReason.staleEvent);
  if (state.eventIds.contains(event.eventId) ||
      state.visitIds.contains(event.visitId)) {
    return ReminderDecision(ReminderReason.duplicateEvent);
  }
  if (!state.enabled) return ReminderDecision(ReminderReason.disabled);
  if (state.pausedUntil?.isAfter(now) ?? false) {
    return ReminderDecision(ReminderReason.paused);
  }
  if (state.pending) return ReminderDecision(ReminderReason.pendingDelivery);
  if (state.lastAttemptAt != null &&
      now.isBefore(state.lastAttemptAt!.add(const Duration(minutes: 15)))) {
    return ReminderDecision(ReminderReason.globalCooldown);
  }
  final reasons = <int, ReminderReason>{};
  final candidates = <Bookmark>[];
  for (final b in bookmarks) {
    if (b.id == null) continue;
    final reason = b.status == BookmarkStatus.completed
        ? ReminderReason.completed
        : b.trigger != event.context
        ? ReminderReason.wrongContext
        : b.status == BookmarkStatus.snoozed &&
              (b.snoozedUntil == null || b.snoozedUntil!.isAfter(now))
        ? ReminderReason.snoozed
        : b.lastReminderSubmittedAt != null &&
              now.isBefore(
                b.lastReminderSubmittedAt!.add(const Duration(hours: 1)),
              )
        ? ReminderReason.itemCooldown
        : ReminderReason.eligible;
    reasons[b.id!] = reason;
    if (reason == ReminderReason.eligible) candidates.add(b);
  }
  candidates.sort((a, b) {
    var order = b.priority.index.compareTo(a.priority.index);
    if (order != 0) return order;
    final aTime = a.lastReminderSubmittedAt, bTime = b.lastReminderSubmittedAt;
    order = aTime == null
        ? (bTime == null ? 0 : -1)
        : (bTime == null ? 1 : aTime.compareTo(bTime));
    if (order != 0) return order;
    order = a.createdAt.compareTo(b.createdAt);
    return order != 0 ? order : a.id!.compareTo(b.id!);
  });
  for (final b in candidates.skip(1)) {
    reasons[b.id!] = ReminderReason.lowerPriority;
  }
  return ReminderDecision(
    candidates.isEmpty ? ReminderReason.empty : ReminderReason.eligible,
    bookmark: candidates.firstOrNull,
    reasons: reasons,
  );
}
