import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:Lexora/main.dart';
import 'package:Lexora/providers.dart';

/* ════════════════════════════════════════════════
   TYPING INDICATOR  (animated 3-dot bounce)
   ════════════════════════════════════════════════ */
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink(); // Removed typing indicator as requested
  }
}

/* ════════════════════════════════════════════════
   CONFIDENCE BAR  (visual progress bar)
   ════════════════════════════════════════════════ */
class ConfidenceBar extends StatefulWidget {
  final int score;
  final String label;
  final Color barColor;

  const ConfidenceBar({
    super.key,
    required this.score,
    required this.label,
    required this.barColor,
  });

  @override
  State<ConfidenceBar> createState() => _ConfidenceBarState();
}

class _ConfidenceBarState extends State<ConfidenceBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _widthAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    _widthAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic)
        .drive(Tween(begin: 0.0, end: widget.score / 100.0));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_outlined,
                  size: 13, color: Colors.white54),
              const SizedBox(width: 5),
              Text(
                "Answer Confidence: ${widget.label} (${widget.score}%)",
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11.5,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          LayoutBuilder(builder: (ctx, constraints) {
            return Container(
              height: 5,
              width: constraints.maxWidth,
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(4),
              ),
              child: AnimatedBuilder(
                animation: _widthAnim,
                builder: (_, __) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: _widthAnim.value,
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.barColor,
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: widget.barColor.withValues(alpha: 0.5),
                          blurRadius: 6,
                        )
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/* ════════════════════════════════════════════════
   CONFIDENCE MARKER PARSER
   Parses <<<CONFIDENCE:score:label:colorHex>>> from bot text.
   ════════════════════════════════════════════════ */
class _ParsedBotMessage {
  final String cleanText;
  final int? score;
  final String? label;
  final Color? color;

  const _ParsedBotMessage({
    required this.cleanText,
    this.score,
    this.label,
    this.color,
  });
}

_ParsedBotMessage _parseConfidence(String raw) {
  final regex = RegExp(
      r'<<<CONFIDENCE:(\d+):([^:]+):([0-9A-Fa-f]{8})>>>');
  final match = regex.firstMatch(raw);

  if (match == null) {
    return _ParsedBotMessage(cleanText: raw);
  }

  final score = int.tryParse(match.group(1)!);
  final label = match.group(2)!;
  final hex = match.group(3)!;
  final colorValue = int.tryParse(hex, radix: 16);
  final color =
  colorValue != null ? Color(colorValue) : const Color(0xFFFFC107);

  final cleanText = raw.replaceAll(regex, "").trimRight();

  return _ParsedBotMessage(
    cleanText: cleanText,
    score: score,
    label: label,
    color: color,
  );
}

/* ════════════════════════════════════════════════
   CHAT WIDGET
   ════════════════════════════════════════════════ */
class ChatWidget extends StatelessWidget {
  final String msg;
  final int chatIndex;
  final bool isClarification;
  final AmbiguityType? ambiguityType;

  const ChatWidget({
    super.key,
    required this.msg,
    required this.chatIndex,
    this.isClarification = false,
    this.ambiguityType,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = chatIndex == 0;
    if (isUser) return _UserBubble(msg: msg);
    return _BotBubble(
      msg: msg,
      isClarification: isClarification,
      ambiguityType: ambiguityType,
    );
  }
}

/* ── User Bubble ──────────────────────────────── */
class _UserBubble extends StatelessWidget {
  final String msg;
  const _UserBubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Image.asset(AssetsManager.userImage, height: 30, width: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ── Bot Bubble ───────────────────────────────── */
class _BotBubble extends StatelessWidget {
  final String msg;
  final bool isClarification;
  final AmbiguityType? ambiguityType;

  const _BotBubble({
    required this.msg,
    required this.isClarification,
    this.ambiguityType,
  });

  @override
  Widget build(BuildContext context) {
    final parsed = _parseConfidence(msg);
    final hasConfidence = parsed.score != null;

    return Material(
      color: isClarification ? const Color(0xFF3A3D50) : cardColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header row ──
            if (isClarification)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Image.asset(AssetsManager.botImage, height: 22, width: 22),
                    const SizedBox(width: 7),
                    const Text(
                      "Lexora needs more info",
                      style: TextStyle(
                        color: Color.fromARGB(200, 193, 214, 252),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(),
                    // ── Ambiguity type badge ──
                    if (ambiguityType != null && ambiguityType != AmbiguityType.none)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: ambiguityType!.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: ambiguityType!.color.withValues(alpha: 0.5),
                              width: 1),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.flag_outlined,
                                size: 10, color: ambiguityType!.color),
                            const SizedBox(width: 4),
                            Text(
                              ambiguityType!.label,
                              style: TextStyle(
                                color: ambiguityType!.color,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Image.asset(AssetsManager.botImage, height: 28, width: 28),
                  const SizedBox(width: 8),
                  const Text(
                    "Lexora",
                    style: TextStyle(
                      color: Color.fromARGB(180, 193, 214, 252),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),

            const SizedBox(height: 6),

            MarkdownBody(
              data: parsed.cleanText,
              styleSheet: MarkdownStyleSheet(
                p: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.5),
                strong: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.bold),
                listBullet: const TextStyle(color: Colors.white, fontSize: 15.5),
                code: TextStyle(
                  backgroundColor: Colors.white10,
                  color: Colors.white70,
                  fontFamily: 'monospace',
                  fontSize: 13,
                ),
              ),
            ),

            if (hasConfidence && !isClarification)
              ConfidenceBar(
                score: parsed.score!,
                label: parsed.label!,
                barColor: parsed.color!,
              ),

            if (!isClarification && msg.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _ActionButton(
                      icon: Icons.copy_rounded,
                      tooltip: "Copy",
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: parsed.cleanText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text("Copied to clipboard"),
                            duration: Duration(seconds: 1),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/* ── Small icon-button used for Copy ──── */
class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: 16, color: Colors.white38),
        ),
      ),
    );
  }
}
