import 'dart:convert';
import 'package:Lexora/chat_widget.dart';
import 'package:Lexora/main.dart';
import 'package:Lexora/providers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

/* ════════════════════════════════════════════════
   SUGGESTION CHIPS DATA
   ════════════════════════════════════════════════ */
const List<Map<String, dynamic>> _suggestions = [
  {
    "label": "Property Rights",
    "icon": Icons.home_work_outlined,
    "prompt": "What are my legal rights as a property owner?",
  },
  {
    "label": "Tenant Laws",
    "icon": Icons.apartment_outlined,
    "prompt": "My landlord is refusing to return my security deposit. What can I do legally?",
  },
  {
    "label": "Consumer Rights",
    "icon": Icons.shield_outlined,
    "prompt": "I received a defective product and the seller refuses to refund. What are my legal options?",
  },
  {
    "label": "Employment Law",
    "icon": Icons.work_outline,
    "prompt": "My employer terminated me without notice. What are my legal rights?",
  },
  {
    "label": "File an FIR",
    "icon": Icons.gavel_outlined,
    "prompt": "How do I file an FIR and what happens after I file one?",
  },
  {
    "label": "Divorce Process",
    "icon": Icons.family_restroom_outlined,
    "prompt": "What is the legal procedure for filing for divorce?",
  },
];

/* ════════════════════════════════════════════════
   CHAT SCREEN
   ════════════════════════════════════════════════ */
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  bool _isTyping = false;

  late final TextEditingController textController;
  late final ScrollController scrollController;
  late final FocusNode focusNode;

  @override
  void initState() {
    super.initState();
    textController = TextEditingController();
    scrollController = ScrollController();
    focusNode = FocusNode();
  }

  @override
  void dispose() {
    textController.dispose();
    scrollController.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<ChatProvider>(context);
    final isEmpty = provider.getChatList.isEmpty;

    return Scaffold(
      appBar: AppBar(
        elevation: 2,
        leading: Padding(
          padding: const EdgeInsets.all(7.0),
          child: Image.asset(AssetsManager.appImage),
        ),
        title: const Text(
          "Lexora",
          style: TextStyle(color: Color.fromARGB(255, 193, 214, 252)),
        ),
        actions: [
          if (!isEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.white54, size: 20),
              tooltip: "Clear chat",
              onPressed: () => _confirmClearChat(provider),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ── Chat list or welcome view ──
            Expanded(
              child: isEmpty
                  ? _WelcomeView(onChipTapped: _handleChipTap)
                  : ListView.builder(
                controller: scrollController,
                itemCount: provider.getChatList.length,
                itemBuilder: (context, index) {
                  final chat = provider.getChatList[index];
                  return ChatWidget(
                    msg: chat.msg,
                    chatIndex: chat.chatIndex,
                    isClarification: chat.isClarification,
                    ambiguityType: chat.ambiguityType,
                  );
                },
              ),
            ),

            // ── Typing indicator ──
            if (_isTyping)
              const Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: TypingIndicator(),
              ),

            // ── Clarification hint banner ──
            if (provider.awaitingClarification)
              Container(
                width: double.infinity,
                color: const Color(0xFF3A3D50),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Row(
                  children: const [
                    Icon(Icons.info_outline,
                        size: 14, color: Color.fromARGB(180, 193, 214, 252)),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        "Answer the question above so Lexora can give you a precise response.",
                        style: TextStyle(
                          color: Color.fromARGB(160, 255, 255, 255),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // ── Input bar ──
            Container(
              color: cardColor,
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: textController,
                      focusNode: focusNode,
                      enabled: !provider.isStreaming,
                      style: TextStyle(
                        color: provider.isStreaming ? Colors.white38 : Colors.white,
                      ),
                      decoration: InputDecoration.collapsed(
                        hintText: provider.awaitingClarification
                            ? "Type your answer…"
                            : "Ask Lexora…",
                        hintStyle: const TextStyle(color: Colors.white38),
                      ),
                      onSubmitted: provider.isStreaming
                          ? null
                          : (_) => _handleSend(provider),
                    ),
                  ),
                  provider.isStreaming
                      ? IconButton(
                    icon: const Icon(Icons.stop, color: Colors.red),
                    onPressed: () {
                      provider.stopStreaming();
                      setState(() => _isTyping = false);
                    },
                  )
                      : IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: () => _handleSend(provider),
                  ),
                  IconButton(
                    icon: const Icon(Icons.image, color: Colors.white),
                    onPressed: provider.isStreaming ? null : () => _handleImageUpload(provider),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /* ── Chip tap ───────────────────────────────── */
  void _handleChipTap(String prompt) {
    textController.text = prompt;
    final provider = Provider.of<ChatProvider>(context, listen: false);
    _handleSend(provider);
  }

  /* ════════════════════════════════════════════
     HANDLE SEND — core routing logic
     ════════════════════════════════════════════ */
  Future<void> _handleSend(ChatProvider provider) async {
    if (provider.isStreaming) return;

    var text = textController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isTyping = true);
    textController.clear();
    focusNode.unfocus();

    // These ALWAYS bypass the assumption dialog — no exceptions
    final bool isGreeting = provider.isGreeting(text);
    final bool isCasual = provider.isCasualChat(text);
    final bool isFormatting = provider.isFormattingInstruction(text);
    // Only treat as theoretical if NOT currently awaiting clarification
    // (prevents "what do you mean?" from being treated as a new theoretical query)
    final bool isTheoretical =
        !provider.awaitingClarification && provider.isTheoreticalQuery(text);
    final bool isFollowUp = provider.awaitingClarification;

    // Show assumption dialog ONLY for fresh practical legal queries
    final bool needsAssumptionDialog =
        !isFollowUp && !isGreeting && !isCasual && !isFormatting && !isTheoretical;

    if (needsAssumptionDialog) {
      final assumptions = await provider.fetchAssumptionsFromGemini(text);

      // AI-classified: if Gemini determined this isn't a legal query at all,
      // decline immediately with animation — no assumption dialog shown
      if (!assumptions.isLegal) {
        await provider.declineNonLegalQuery(text);
        scrollToEnd();
        setState(() => _isTyping = false);
        return;
      }

      provider.currentAssumptions = assumptions;
      provider.assumptionsConfirmed = false;

      if (!mounted) return;
      final result = await showAssumptionDialog(context, assumptions, text);

      if (!result.confirmed) {
        setState(() => _isTyping = false);
        return;
      }

      text = result.query;
      provider.confirmAssumptions(corrected: result.corrected);
    }

    await provider.sendMessage(text, isFollowUp: isFollowUp);

    scrollToEnd();
    setState(() => _isTyping = false);
  }

  /* ── Scroll to bottom ───────────────────────── */
  void scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.animateTo(
        scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  /* ── Image upload ───────────────────────────── */
  Future<void> _handleImageUpload(ChatProvider provider) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(source: ImageSource.gallery);
      if (pickedFile == null) return;

      final bytes = await pickedFile.readAsBytes();
      final base64Img = base64Encode(bytes);

      setState(() => _isTyping = true);
      provider.addUserMessage(msg: "[Image uploaded]");
      await provider.handleImageReply(base64Img);

      scrollToEnd();
      setState(() => _isTyping = false);
    } catch (_) {
      setState(() => _isTyping = false);
    }
  }

  /* ── Clear chat confirmation ─────────────────── */
  Future<void> _confirmClearChat(ChatProvider provider) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: cardColor,
        title: const Text("Clear Chat", style: TextStyle(color: Colors.white)),
        content: const Text("Start a fresh conversation?",
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel")),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Clear")),
        ],
      ),
    );
    if (ok == true) provider.clearChat();
  }
}

/* ════════════════════════════════════════════════
   WELCOME VIEW
   ════════════════════════════════════════════════ */
class _WelcomeView extends StatelessWidget {
  final void Function(String prompt) onChipTapped;
  const _WelcomeView({required this.onChipTapped});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: cardColor,
              border: Border.all(
                  color: const Color.fromARGB(60, 193, 214, 252), width: 1.5),
            ),
            child: Image.asset(AssetsManager.appImage, height: 52, width: 52),
          ),
          const SizedBox(height: 16),
          const Text(
            "Hello, I'm Lexora",
            style: TextStyle(
              color: Color.fromARGB(255, 193, 214, 252),
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            "Your AI-powered legal companion.\nAsk me anything about law — I'll ask the right questions to give you the most precise answer.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 13.5, height: 1.6),
          ),
          const SizedBox(height: 30),
          const Align(
            alignment: Alignment.center,
            child: Text(
              "QUICK TOPICS",
              style: TextStyle(
                  color: Colors.white30, fontSize: 11,
                  letterSpacing: 2, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _suggestions.map((s) => _SuggestionChip(
              label: s["label"] as String,
              icon: s["icon"] as IconData,
              onTap: () => onChipTapped(s["prompt"] as String),
            )).toList(),
          ),
          const SizedBox(height: 36),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.info_outline, size: 13, color: Colors.white24),
              SizedBox(width: 5),
              Text(
                "Lexora may ask clarifying questions\nbefore answering to ensure accuracy.",
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white24, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ── Suggestion chip ──────────────────────────── */
class _SuggestionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _SuggestionChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: const Color.fromARGB(50, 193, 214, 252), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color.fromARGB(200, 193, 214, 252)),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

/* ════════════════════════════════════════════════
   ASSUMPTION DIALOG — fully editable fields
   ════════════════════════════════════════════════ */
Future<({bool confirmed, String query, LegalAssumptions? corrected})>
showAssumptionDialog(
    BuildContext context,
    LegalAssumptions assumptions,
    String originalText,
    ) async {
  final queryCtrl = TextEditingController(text: originalText);
  final jurisdictionCtrl = TextEditingController(text: assumptions.jurisdiction);
  final lawTypeCtrl = TextEditingController(text: assumptions.lawType);
  final userRoleCtrl = TextEditingController(text: assumptions.userRole);

  final result = await showDialog<({bool confirmed, String query, LegalAssumptions? corrected})>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      Widget field(String label, TextEditingController ctrl, IconData icon) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 12, color: const Color.fromARGB(160, 193, 214, 252)),
                const SizedBox(width: 5),
                Text(label,
                    style: const TextStyle(
                        color: Color.fromARGB(160, 193, 214, 252),
                        fontSize: 11, letterSpacing: 0.5, fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 4),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2D3E),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: TextField(
                  controller: ctrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration.collapsed(hintText: ""),
                ),
              ),
            ],
          ),
        );
      }

      return AlertDialog(
        backgroundColor: const Color(0xFF3C3F52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: const [
          Icon(Icons.auto_awesome,
              color: Color.fromARGB(200, 193, 214, 252), size: 18),
          SizedBox(width: 8),
          Text("Lexora's Assumptions",
              style: TextStyle(
                  color: Color.fromARGB(255, 193, 214, 252),
                  fontSize: 16, fontWeight: FontWeight.w600)),
        ]),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Lexora inferred these from your query.\nCorrect any that are wrong:",
                style: TextStyle(color: Colors.white54, fontSize: 12.5, height: 1.5),
              ),
              const SizedBox(height: 14),
              field("JURISDICTION", jurisdictionCtrl, Icons.public),
              field("LAW TYPE", lawTypeCtrl, Icons.gavel),
              field("YOUR ROLE", userRoleCtrl, Icons.person_outline),
              const Divider(color: Colors.white12),
              const SizedBox(height: 8),
              Row(children: const [
                Icon(Icons.edit_outlined, size: 12, color: Colors.white38),
                SizedBox(width: 5),
                Text("YOUR QUERY",
                    style: TextStyle(
                        color: Colors.white38, fontSize: 11, letterSpacing: 0.5)),
              ]),
              const SizedBox(height: 4),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2D3E),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: TextField(
                  controller: queryCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5),
                  maxLines: 3, minLines: 1,
                  decoration: const InputDecoration.collapsed(
                      hintText: "Edit your query here if needed…",
                      hintStyle: TextStyle(color: Colors.white24, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                "All fields are editable. Tap Confirm when ready.",
                style: TextStyle(color: Colors.white24, fontSize: 11),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
                ctx, (confirmed: false, query: originalText, corrected: null)),
            child: const Text("Cancel", style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color.fromARGB(220, 193, 214, 252),
              foregroundColor: const Color(0xFF292A37),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              final corrected = LegalAssumptions(
                jurisdiction: jurisdictionCtrl.text.trim(),
                lawType: lawTypeCtrl.text.trim(),
                userRole: userRoleCtrl.text.trim(),
              );
              Navigator.pop(ctx, (
              confirmed: true,
              query: queryCtrl.text.trim(),
              corrected: corrected,
              ));
            },
            child: const Text("Confirm",
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      );
    }),
  );

  queryCtrl.dispose();
  jurisdictionCtrl.dispose();
  lawTypeCtrl.dispose();
  userRoleCtrl.dispose();

  return result ?? (confirmed: false, query: originalText, corrected: null);
}
