import 'dart:math';

import 'package:intl/intl.dart';

import '../../../app/router/routes.dart';
import '../domain/entities/chat.dart';

/// Pure Channels logic (no Flutter, no Riverpod), ported from the webapp's
/// `teamChat/presentation/lib/*` so both clients group, label and encode the
/// same way. Everything here is unit-tested.

// ── limits (docs/apis/team-chat.md) ──────────────────────────────────────────
const maxBodyLength = 4000;
const maxFilesPerMessage = 10;
const maxLinksPerMessage = 10;
const maxFileBytes = 25 * 1024 * 1024;
const maxVoiceDuration = Duration(minutes: 5);
const typingTtl = Duration(seconds: 5);
const typingThrottle = Duration(milliseconds: 2500);
const quickReactions = ['👍', '❤️', '😂', '🎉', '😮', '🙏'];

/// A run of messages from one sender collapses under one avatar + name until
/// this much time passes between two of them.
const groupGap = Duration(minutes: 5);

final _rand = Random.secure();

/// An idempotency key for a send (≤ 64 chars). A retry reuses it, so a send
/// that reached the server before the network dropped is not duplicated.
String newClientId() {
  final bytes = List<int>.generate(12, (_) => _rand.nextInt(256));
  return 'm-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-'
      '${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}

// ── list / badge ─────────────────────────────────────────────────────────────
String unreadBadge(int count) => count > 99 ? '99+' : '$count';

/// The list's two sections, as on the webapp: channels by creation (oldest
/// first), DMs by most recent activity (server order). [query] filters the
/// loaded rows by name on the device (there is no server search).
({List<ChatConversation> channels, List<ChatConversation> directs})
    splitInbox(List<ChatConversation> rows, {String query = ''}) {
  final q = query.trim().toLowerCase();
  bool hit(ChatConversation c) =>
      q.isEmpty || c.displayName.toLowerCase().contains(q);
  final channels = [
    for (final c in rows)
      if (c.isGroup && hit(c)) c
  ]..sort((a, b) => (a.createdAt ?? DateTime(0))
      .compareTo(b.createdAt ?? DateTime(0)));
  final directs = [
    for (final c in rows)
      if (c.isDirect && hit(c)) c
  ];
  return (channels: channels, directs: directs);
}

/// Initials for an avatar: "Anjana Menon" → "AM", "sales" → "S".
String initialsOf(String name) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters1.toUpperCase();
  return (parts.first.characters1 + parts.last.characters1).toUpperCase();
}

extension on String {
  String get characters1 => isEmpty ? '' : String.fromCharCode(runes.first);
}

// ── message list ─────────────────────────────────────────────────────────────
bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Yesterday", a weekday within the last week, else "3 Dec" (with
/// the year when it is not this year).
String dayLabel(DateTime day, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final d = DateTime(day.year, day.month, day.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return DateFormat('EEEE').format(d);
  return d.year == n.year
      ? DateFormat('d MMM').format(d)
      : DateFormat('d MMM y').format(d);
}

String timeLabel(DateTime t) => DateFormat('h:mm a').format(t);

/// Whether [message] continues [previous]'s run (no avatar / name row).
bool continuesRun(ChatMessage? previous, ChatMessage message) {
  if (previous == null) return false;
  if (previous.isSystem || message.isSystem) return false;
  if (message.replyTo != null) return false;
  if (previous.sender?.userId != message.sender?.userId) return false;
  final a = previous.createdAt, b = message.createdAt;
  if (a == null || b == null) return false;
  if (!sameDay(a, b)) return false;
  return b.difference(a).abs() <= groupGap;
}

/// Whether a day divider goes above [message].
bool startsDay(ChatMessage? previous, ChatMessage message) {
  final b = message.createdAt;
  if (b == null) return false;
  final a = previous?.createdAt;
  return a == null || !sameDay(a, b);
}

/// Merges [incoming] into [current]: one entry per message (an optimistic
/// copy is replaced by the server's by `client_id`), ascending by seq.
List<ChatMessage> mergeMessages(
    List<ChatMessage> current, Iterable<ChatMessage> incoming) {
  final byId = <String, ChatMessage>{
    for (final m in current) m.messageId: m,
  };
  for (final m in incoming) {
    if (m.clientId != null) {
      byId.removeWhere((_, old) =>
          !old.isConfirmed && old.clientId == m.clientId);
    }
    byId[m.messageId] = m;
  }
  return byId.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
}

/// The highest seq the server has confirmed (optimistic sends excluded).
int lastConfirmedSeq(List<ChatMessage> messages) {
  for (final m in messages.reversed) {
    if (m.isConfirmed) return m.seq;
  }
  return 0;
}

// ── permissions ──────────────────────────────────────────────────────────────
/// A DM with a deactivated colleague is history only (`CONVERSATION_READ_ONLY`).
bool isReadOnly(ChatConversation c) =>
    c.isDirect && c.directPeer != null && !c.directPeer!.isActive;

bool canEditMessage(ChatMessage m, String myId) =>
    !m.isSystem && !m.isDeleted && m.isConfirmed && m.sender?.userId == myId;

bool canDeleteMessage(ChatMessage m, ChatConversation c, String myId) =>
    !m.isSystem &&
    !m.isDeleted &&
    m.isConfirmed &&
    (m.sender?.userId == myId || (c.isGroup && c.amAdmin));

/// Group admins rename, describe, add / remove people and change roles.
bool canManageChannel(ChatConversation c) => c.isGroup && c.amAdmin;

/// Retention: either person in a DM, admins in a group.
bool canChangeRetention(ChatConversation c) => c.isDirect || c.amAdmin;

/// The Details panel's member order: you, then admins, then by name.
List<ChatMember> sortMembers(List<ChatMember> members, String myId) {
  int rank(ChatMember m) =>
      m.user.userId == myId ? 0 : (m.isAdmin ? 1 : 2);
  return [...members]..sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0
          ? r
          : a.user.name.toLowerCase().compareTo(b.user.name.toLowerCase());
    });
}

// ── system messages ──────────────────────────────────────────────────────────
/// "Asha added Ravi and Meera", "You renamed the channel to sales-team"…
String describeSystemEvent(ChatMessage m,
    {required String myId, Map<String, String> names = const {}}) {
  final p = m.systemPayload ?? const {};
  String who(Object? id) {
    if (id == null) return 'Someone';
    if ('$id' == myId) return 'You';
    return names['$id'] ?? 'Someone';
  }

  String list(Object? ids) {
    final all = ids is List ? [for (final i in ids) who(i)] : <String>[];
    if (all.isEmpty) return 'people';
    if (all.length == 1) return all.first;
    return '${all.sublist(0, all.length - 1).join(', ')} and ${all.last}';
  }

  String days(Object? d) => d == null ? 'off' : '$d days';
  final actor = who(p['actor_id']);
  return switch (p['event']) {
    'created' => '$actor created this channel',
    'members_added' => '$actor added ${list(p['user_ids'])}',
    'member_removed' => '$actor removed ${who(p['user_id'])}',
    'member_left' => '${who(p['user_id'] ?? p['actor_id'])} left',
    'admin_promoted' => '$actor made ${who(p['user_id'])} an admin',
    'renamed' => '$actor renamed the channel to ${p['title'] ?? ''}',
    'retention_changed' =>
      '$actor set messages to delete after ${days(p['retention_days'])}',
    'retention_clamped' =>
      'Message history is now kept for ${days(p['retention_days'])} '
          '(organization limit)',
    _ => 'Channel updated',
  };
}

/// The inbox row's preview line.
String previewText(ChatConversation c, {required String myId}) {
  final m = c.lastMessage;
  if (m == null) return c.isGroup ? c.description : '';
  if (m.deleted) return 'Message deleted';
  if (m.kind == MessageKind.system) {
    return describeSystemEvent(
        ChatMessage(
            messageId: m.messageId,
            conversationId: c.conversationId,
            seq: m.seq,
            kind: MessageKind.system,
            systemPayload: m.systemPayload),
        myId: myId);
  }
  final text = m.body.replaceAll(RegExp(r'#\[\d+\]'), '🔗').trim();
  final body = text.isEmpty && m.hasAttachments ? '📎 Attachment' : text;
  final who = m.sender?.userId == myId
      ? 'You: '
      : (c.isGroup && m.sender != null
          ? '${m.sender!.name.split(' ').first}: '
          : '');
  return '$who$body';
}

// ── rendering a body ─────────────────────────────────────────────────────────
sealed class BodySegment {
  const BodySegment();
}

class TextSegment extends BodySegment {
  const TextSegment(this.text);
  final String text;
}

class MentionSegment extends BodySegment {
  const MentionSegment(this.text, {required this.userId});
  final String text;
  final String userId;
}

class ChipSegment extends BodySegment {
  const ChipSegment(this.index);
  final int index;
}

/// Splits a wire body into text, `@Name` mentions (only names of
/// [mentionNames], so an email address stays text) and `#[N]` chips.
List<BodySegment> parseBody(String body,
    {Map<String, String> mentionNames = const {}, int linkCount = 0}) {
  final mentions = [
    for (final e in mentionNames.entries)
      if (e.value.isNotEmpty) (id: e.key, label: '@${e.value}')
  ]..sort((a, b) => b.label.length.compareTo(a.label.length));
  final out = <BodySegment>[];
  final buf = StringBuffer();
  void flush() {
    if (buf.isNotEmpty) out.add(TextSegment(buf.toString()));
    buf.clear();
  }

  var i = 0;
  while (i < body.length) {
    final ch = body[i];
    if (ch == '#') {
      final m = RegExp(r'#\[(\d+)\]').matchAsPrefix(body, i);
      if (m != null) {
        final n = int.parse(m.group(1)!);
        if (n < linkCount) {
          flush();
          out.add(ChipSegment(n));
          i = m.end;
          continue;
        }
      }
    }
    if (ch == '@' && !_isWordChar(i > 0 ? body[i - 1] : null)) {
      final hit = mentions.where((c) =>
          body.startsWith(c.label, i) &&
          !_isWordChar(i + c.label.length < body.length
              ? body[i + c.label.length]
              : null));
      if (hit.isNotEmpty) {
        flush();
        out.add(MentionSegment(hit.first.label, userId: hit.first.id));
        i += hit.first.label.length;
        continue;
      }
    }
    buf.write(ch);
    i++;
  }
  flush();
  return out;
}

// ── composer: draft ⇄ wire (webapp composerText.ts) ──────────────────────────
final _word = RegExp(r'[\p{L}\p{N}_]', unicode: true);
bool _isWordChar(String? ch) => ch != null && _word.hasMatch(ch);

class MentionEntry {
  const MentionEntry({required this.userId, required this.label});
  final String userId;

  /// The person's name, without "@".
  final String label;
}

class LinkEntry {
  const LinkEntry({
    required this.recordType,
    required this.recordId,
    required this.token,
    required this.title,
  });
  final String recordType;
  final String recordId;
  final String token;
  final String title;

  String get label => '#$token:$title';
}

sealed class ActiveTrigger {
  const ActiveTrigger(this.start);
  final int start;
}

class MentionTrigger extends ActiveTrigger {
  const MentionTrigger(super.start, this.query);
  final String query;
}

/// `#` alone (choosing a type) → [token] null; `#projects:web` → token
/// "projects", query "web".
class LinkTrigger extends ActiveTrigger {
  const LinkTrigger(super.start, {this.token, this.query = ''});
  final String? token;
  final String query;
}

/// The `@…` or `#…` being typed just before the caret, or null. The trigger
/// must start a word (`a@b.com`, `issue#4` don't open a picker) and the query
/// cannot span a line.
ActiveTrigger? activeTriggerAt(String text, int caret) {
  if (caret < 0 || caret > text.length) return null;
  final before = text.substring(0, caret);
  final at = before.lastIndexOf('@');
  final hash = before.lastIndexOf('#');
  final start = max(at, hash);
  if (start < 0 || _isWordChar(start > 0 ? text[start - 1] : null)) {
    return null;
  }
  final query = before.substring(start + 1);
  if (query.length > 60 || query.contains('\n') || query.startsWith(' ')) {
    return null;
  }
  if (start == at) {
    if (query.contains('@')) return null;
    if (' '.allMatches(query).length > 2) return null;
    return MentionTrigger(start, query);
  }
  final colon = query.indexOf(':');
  if (colon < 0) {
    if (RegExp(r'\s').hasMatch(query)) return null;
    return LinkTrigger(start, query: query);
  }
  final token = query.substring(0, colon);
  if (!RegExp(r'^[a-z-]+$').hasMatch(token)) return null;
  return LinkTrigger(start, token: token, query: query.substring(colon + 1));
}

/// Replaces `[start, caret)` with [insert] plus one space; returns the new
/// text and caret (after that space).
({String text, int caret}) replaceRange(
    String text, int start, int caret, String insert) {
  final after = text.substring(caret);
  final spacer = after.startsWith(' ') ? '' : ' ';
  return (
    text: text.substring(0, start) + insert + spacer + after,
    caret: start + insert.length + 1,
  );
}

class WirePayload {
  const WirePayload(
      {required this.body,
      required this.mentionedUserIds,
      required this.links});
  final String body;
  final List<String> mentionedUserIds;
  final List<LinkEntry> links;
}

/// Draft → wire. Mentions stay as `@Name` and are listed in
/// `mentionedUserIds`; each record token becomes `#[N]` (a record named twice
/// gets one link and two markers). A token deleted from the draft is simply
/// not sent. With [fixedLinkOrder] (editing) each marker keeps its original
/// index: the server keeps a message's links and an edit cannot change them.
WirePayload toWire(
    String draft, List<MentionEntry> mentions, List<LinkEntry> links,
    {bool fixedLinkOrder = false}) {
  final candidates = [
    for (var i = 0; i < mentions.length; i++)
      (label: '@${mentions[i].label}', mention: true, index: i),
    for (var i = 0; i < links.length; i++)
      (label: links[i].label, mention: false, index: i),
  ]
    ..removeWhere((c) => c.label.length <= 1)
    ..sort((a, b) => b.label.length.compareTo(a.label.length));

  final mentioned = <String>[];
  final wireLinks = <LinkEntry>[];
  final linkIndex = <String, int>{};
  final body = StringBuffer();
  var i = 0;
  while (i < draft.length) {
    final ch = draft[i];
    if ((ch == '@' || ch == '#') &&
        !_isWordChar(i > 0 ? draft[i - 1] : null)) {
      final hit = candidates.where((c) =>
          draft.startsWith(c.label, i) &&
          !_isWordChar(i + c.label.length < draft.length
              ? draft[i + c.label.length]
              : null));
      if (hit.isNotEmpty) {
        final c = hit.first;
        if (c.mention) {
          final id = mentions[c.index].userId;
          if (!mentioned.contains(id)) mentioned.add(id);
          body.write(c.label);
        } else if (fixedLinkOrder) {
          body.write('#[${c.index}]');
        } else {
          final l = links[c.index];
          final key = '${l.recordType}:${l.recordId}';
          final n = linkIndex.putIfAbsent(key, () {
            wireLinks.add(l);
            return wireLinks.length - 1;
          });
          body.write('#[$n]');
        }
        i += c.label.length;
        continue;
      }
    }
    body.write(ch);
    i++;
  }
  return WirePayload(
    body: body.toString().trim(),
    mentionedUserIds: mentioned,
    links: fixedLinkOrder ? links : wireLinks,
  );
}

/// Wire → draft, for editing a sent message: `#[N]` becomes the readable
/// token of `links[N]`, and the mention / link entries are rebuilt.
({String draft, List<MentionEntry> mentions, List<LinkEntry> links}) fromWire(
    ChatMessage m,
    {Map<String, String> names = const {}}) {
  final links = [
    for (final c in m.links)
      LinkEntry(
        recordType: c.recordType,
        recordId: c.recordId,
        token: c.token.isEmpty ? c.recordType : c.token,
        title: c.state == ChipState.visible && c.title.isNotEmpty
            ? c.title
            : (c.typeLabel.isEmpty ? 'record' : c.typeLabel),
      ),
  ];
  final draft = m.body.replaceAllMapped(RegExp(r'#\[(\d+)\]'), (match) {
    final n = int.parse(match.group(1)!);
    return n < links.length ? links[n].label : match.group(0)!;
  });
  final mentions = [
    for (final id in m.mentionedUserIds)
      if (names[id] case final name?) MentionEntry(userId: id, label: name),
  ];
  return (draft: draft, mentions: mentions, links: links);
}

// ── records ──────────────────────────────────────────────────────────────────
/// Where a linked record opens in the app, or null when it has no screen.
String? recordRoute(RecordChip c) {
  if (c.state != ChipState.visible) return null;
  final id = Uri.encodeQueryComponent(c.recordId);
  return switch (c.recordType) {
    'lead' => '${Routes.leadDetail}?id=$id',
    'customer' => '${Routes.customerDetail}?id=$id',
    'task' => '${Routes.taskDetail}?id=$id',
    'followup' => '${Routes.followupDetail}?id=$id',
    'quotation' => '${Routes.quoteDetail}?id=$id',
    'project' => '${Routes.projectDetail}?id=$id',
    'project_task' => '${Routes.opsTaskDetail}?id=$id',
    'issue' => '${Routes.ticketDetail}?id=$id',
    _ => null,
  };
}

/// "Lead · Won · Kalyan Silks" under a record card's title.
String chipSubtitle(RecordChip c) => [c.typeLabel, c.status, c.context]
    .where((s) => s.trim().isNotEmpty)
    .join(' · ');

String chipTitle(RecordChip c) => switch (c.state) {
      ChipState.visible => c.title.isEmpty ? c.typeLabel : c.title,
      ChipState.restricted => 'Restricted record',
      ChipState.gone => 'Record no longer available',
    };

String fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String durationLabel(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
