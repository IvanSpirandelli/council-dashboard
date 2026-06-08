import 'package:flutter/material.dart';

/// Horizontal strip above the agent graph that shows the focused agent's
/// ordered **prompt parts** — the blocks in its manifest `context` list —
/// and lets the user drag them to reorder. The new order is written
/// straight back into that agent's `context` list in the manifest.
///
/// Behaviour:
/// - Nothing focused (or a non-LLM node focused) → a hint to pick an agent.
/// - An LLM agent focused → every prompt part, in order, numbered, and
///   draggable. `resource` parts resolve to their topology node
///   (file / generated / human_override) and stay tappable to open the
///   resource; `generated` parts also show the producing-script chip.
///   Non-resource parts (raw / task / extra_context / history) render as
///   read-only cards — edit their text in your IDE.
class InputBar extends StatefulWidget {
  const InputBar({
    super.key,
    required this.nodes,
    required this.focusedNodeId,
    this.onInputTap,
    this.onScriptTap,
    this.onReorder,
  });

  final List<Map<String, dynamic>> nodes;
  final String? focusedNodeId;

  /// Fired when a `resource` part's tile is tapped — opens the resource.
  /// The node passed is the resolved topology node, not the context block.
  final void Function(Map<String, dynamic> node)? onInputTap;

  /// Fired when the small script chip above a `generated` resource part is
  /// tapped. The node passed is the resolved topology node.
  final void Function(Map<String, dynamic> node)? onScriptTap;

  /// Fired after a drag-reorder, with the adjusted destination index:
  /// (agentId, oldIndex, newIndex).
  final void Function(String agentId, int oldIndex, int newIndex)? onReorder;

  @override
  State<InputBar> createState() => _InputBarState();
}

class _InputBarState extends State<InputBar> {
  // Local copy of the focused agent's parts so the reorderable list can
  // reflect a drag immediately. Re-synced from props whenever the focused
  // agent or its part ordering changes (e.g. after a save round-trips
  // through the backend and the topology provider refetches).
  List<Map<String, dynamic>> _parts = const [];
  String? _sig;

  Map<String, dynamic>? get _focusedNode {
    final id = widget.focusedNodeId;
    if (id == null) return null;
    for (final n in widget.nodes) {
      if (n['id'] == id) return n;
    }
    return null;
  }

  /// The focused node iff it's an LLM agent carrying a `context` list.
  Map<String, dynamic>? get _focusedAgent {
    final n = _focusedNode;
    if (n == null || n['kind'] != 'llm' || n['context'] is! List) return null;
    return n;
  }

  List<Map<String, dynamic>> _incomingParts(Map<String, dynamic> agent) => [
        for (final c in (agent['context'] as List))
          if (c is Map) c.cast<String, dynamic>(),
      ];

  String _signature(String agentId, List<Map<String, dynamic>> parts) {
    final b = StringBuffer(agentId);
    for (final p in parts) {
      b.write('|${p['kind']}:${p['ref'] ?? p['header'] ?? ''}');
    }
    return b.toString();
  }

  void _resync() {
    final agent = _focusedAgent;
    if (agent == null) {
      _parts = const [];
      _sig = null;
      return;
    }
    _parts = _incomingParts(agent);
    _sig = _signature(agent['id'] as String, _parts);
  }

  @override
  void initState() {
    super.initState();
    _resync();
  }

  @override
  void didUpdateWidget(InputBar old) {
    super.didUpdateWidget(old);
    final agent = _focusedAgent;
    final nextSig = agent == null
        ? null
        : _signature(agent['id'] as String, _incomingParts(agent));
    if (nextSig != _sig) _resync();
  }

  Map<String, dynamic>? _resolveResource(String? ref) {
    if (ref == null) return null;
    for (final n in widget.nodes) {
      if (n['id'] == ref) return n;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final agent = _focusedAgent;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF7F8FA),
        border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0))),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _Header(agent: agent),
          const SizedBox(height: 6),
          if (agent == null)
            const _Hint()
          else
            SizedBox(
              height: 104,
              child: ReorderableListView.builder(
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                itemCount: _parts.length,
                onReorder: (oldI, newI) {
                  setState(() {
                    if (newI > oldI) newI -= 1;
                    final item = _parts.removeAt(oldI);
                    _parts.insert(newI, item);
                  });
                  widget.onReorder?.call(agent['id'] as String, oldI, newI);
                },
                itemBuilder: (context, i) {
                  final part = _parts[i];
                  return Padding(
                    key: ValueKey(
                        'part-$i-${part['kind']}-${part['ref'] ?? part['header'] ?? ''}'),
                    padding: const EdgeInsets.only(right: 8),
                    child: _PartCard(
                      part: part,
                      orderIndex: i + 1,
                      dragIndex: i,
                      resourceNode: part['kind'] == 'resource'
                          ? _resolveResource(part['ref'] as String?)
                          : null,
                      onInputTap: widget.onInputTap,
                      onScriptTap: widget.onScriptTap,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({this.agent});
  final Map<String, dynamic>? agent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(Icons.input, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Text(
          'Inputs',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        if (agent != null) ...[
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward, size: 12, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '${agent!['label'] ?? agent!['id']} · drag to reorder',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(Icons.touch_app_outlined,
              size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Select an agent in the graph to view and reorder its prompt parts.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _PartCard extends StatelessWidget {
  const _PartCard({
    required this.part,
    required this.orderIndex,
    required this.dragIndex,
    required this.resourceNode,
    required this.onInputTap,
    required this.onScriptTap,
  });

  final Map<String, dynamic> part;
  final int orderIndex;
  // Index in the reorderable list — only the drag-handle icon starts a
  // drag, so the rest of the tile stays a clean tap target.
  final int dragIndex;
  // Resolved topology node for a `resource` part; null otherwise.
  final Map<String, dynamic>? resourceNode;
  final void Function(Map<String, dynamic> node)? onInputTap;
  final void Function(Map<String, dynamic> node)? onScriptTap;

  @override
  Widget build(BuildContext context) {
    final kind = (part['kind'] as String?) ?? '';
    final isResource = kind == 'resource';
    final node = isResource ? resourceNode : null;
    final nodeKind = node?['kind'] as String?; // file / generated / human_override
    final isGenerated = nodeKind == 'generated';
    final source = isGenerated ? (node?['source'] as String?) : null;
    final scriptName = source?.split('/').last;

    final String title;
    if (isResource) {
      title = (node?['label'] as String?) ??
          (part['ref'] as String?) ??
          '(missing ref)';
    } else {
      final header = part['header'] as String?;
      final text = part['text'] as String?;
      title = (header != null && header.isNotEmpty)
          ? header
          : (text != null && text.isNotEmpty)
              ? text
              : _humanKind(kind);
    }

    final bg = isResource ? _bgForNode(nodeKind) : _bgForPart(kind);
    final icon = isResource ? _iconForNode(nodeKind) : _iconForPart(kind);
    final tap = onInputTap;
    final VoidCallback? onTileTap;
    if (isResource) {
      // Resource → open the existing file/rendered dialog.
      onTileTap = (node != null && tap != null) ? () => tap(node) : null;
    } else {
      // Non-resource parts (task / raw / extra_context / history) carry
      // their content inline in the manifest block — show it in a small
      // read-only popup so tapping the tile reveals the text.
      onTileTap = () => _showPartDialog(context, part);
    }

    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTileTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: Colors.black87, width: 1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _OrderBadge(orderIndex),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _kindLabel(kind, nodeKind),
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Colors.black54,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  // Only this handle starts a drag, so taps anywhere else on
                  // the tile reach the InkWell (open file / show part text).
                  ReorderableDragStartListener(
                    index: dragIndex,
                    child: const MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Icon(Icons.drag_indicator,
                          size: 14, color: Colors.black38),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 14, color: Colors.black87),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.black,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return SizedBox(
      width: 160,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (scriptName != null) ...[
            _ScriptChip(
              name: scriptName,
              fullPath: source!,
              onTap: (onScriptTap == null || node == null)
                  ? null
                  : () => onScriptTap!(node),
            ),
            const SizedBox(height: 3),
            const Icon(Icons.arrow_downward, size: 10, color: Color(0xFF9E9E9E)),
            const SizedBox(height: 2),
          ],
          tile,
        ],
      ),
    );
  }
}

class _OrderBadge extends StatelessWidget {
  const _OrderBadge(this.n);
  final int n;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFF34495E),
        shape: BoxShape.circle,
      ),
      child: Text(
        '$n',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ScriptChip extends StatelessWidget {
  const _ScriptChip({
    required this.name,
    required this.fullPath,
    this.onTap,
  });
  final String name;
  final String fullPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: fullPath,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFEDE7F6),
              border: Border.all(color: const Color(0xFFB39DDB)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.code, size: 11, color: Colors.black87),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    name,
                    style: const TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Read-only popup for a non-resource prompt part (task / raw /
/// extra_context / history). Shows the block's header + text exactly as it
/// sits in the manifest. `extra_context` has no static text (it's filled at
/// runtime), and `history` is a rolling window — both say so instead of
/// showing an empty body. Edit the actual text in your IDE.
void _showPartDialog(BuildContext context, Map<String, dynamic> part) {
  final kind = (part['kind'] as String?) ?? '';
  final header = part['header'] as String?;
  final text = part['text'] as String?;
  final trimmed = (text ?? '').trim();
  // A `raw` block's text is typically a single template token like
  // `{{candidate_blocks}}` that the council substitutes with live data at
  // call time. Showing the bare token isn't useful, so explain it — but a
  // `task` block (instructions with inline {{...}} placeholders) is real
  // authored text and shown verbatim.
  final isPlaceholderOnly = RegExp(r'^\{\{[^{}]+\}\}$').hasMatch(trimmed);
  final String body;
  if (text != null && text.isNotEmpty && !isPlaceholderOnly) {
    body = text;
  } else if (isPlaceholderOnly) {
    final varName = trimmed.replaceAll(RegExp(r'[{}]'), '').trim();
    body = 'Runtime-substituted placeholder: $trimmed\n\n'
        'The council replaces `$varName` with live data at call time '
        '(e.g. the candidates proposed this round, runtime context, or the '
        'decider\'s submission). The manifest stores only the placeholder; '
        'the rendered content appears in the round\'s recorded prompt.';
  } else if (kind == 'extra_context') {
    body = '(filled at runtime — e.g. the critic\'s re-prompt directions; '
        'no static text in the manifest)';
  } else if (kind == 'history') {
    final window = part['window'];
    body = window == null
        ? '(rolling council history; window defaults to the agent\'s '
            'history_window)'
        : '(rolling council history; window = $window)';
  } else {
    body = '(no text on this block)';
  }

  showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Icon(_iconForPart(kind), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (header != null && header.isNotEmpty)
                          ? header
                          : _humanKind(kind),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    kind.replaceAll('_', ' '),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F7F7),
                    border: Border.all(color: const Color(0xFFE0E0E0)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      body,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String _humanKind(String kind) => kind.replaceAll('_', ' ');

String _kindLabel(String kind, String? nodeKind) {
  final k = kind == 'resource' ? (nodeKind ?? 'resource') : kind;
  return k.replaceAll('_', ' ').toUpperCase();
}

Color _bgForNode(String? kind) {
  switch (kind) {
    case 'file':
      return const Color(0xFFE3F2FD);
    case 'generated':
      return const Color(0xFFE0F2F1);
    case 'human_override':
      return const Color(0xFFFFE0B2);
    default:
      return const Color(0xFFE0E0E0);
  }
}

IconData _iconForNode(String? kind) {
  switch (kind) {
    case 'file':
      return Icons.description_outlined;
    case 'generated':
      return Icons.settings_suggest_outlined;
    case 'human_override':
      return Icons.person_outline;
    default:
      return Icons.help_outline;
  }
}

Color _bgForPart(String kind) {
  switch (kind) {
    case 'task':
      return const Color(0xFFFFF9C4);
    case 'raw':
      return const Color(0xFFECEFF1);
    case 'extra_context':
      return const Color(0xFFF3E5F5);
    case 'history':
      return const Color(0xFFE8F5E9);
    default:
      return const Color(0xFFEEEEEE);
  }
}

IconData _iconForPart(String kind) {
  switch (kind) {
    case 'task':
      return Icons.assignment_outlined;
    case 'raw':
      return Icons.data_object;
    case 'extra_context':
      return Icons.add_comment_outlined;
    case 'history':
      return Icons.history;
    default:
      return Icons.notes;
  }
}
