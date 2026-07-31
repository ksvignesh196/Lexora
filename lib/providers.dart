import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

const String baseUrl = "https://generativelanguage.googleapis.com/v1/models";
final String apiKey = dotenv.env['GEMINI_API_KEY']!;

enum AnswerMode { greeting, legal }

/* ════════════════════════════════════════════════
   AMBIGUITY TYPE
   ════════════════════════════════════════════════ */
enum AmbiguityType { jurisdictional, role, temporal, factual, relational, scope, none }

extension AmbiguityTypeExt on AmbiguityType {
  String get label {
    switch (this) {
      case AmbiguityType.jurisdictional: return "Jurisdictional";
      case AmbiguityType.role:           return "Role";
      case AmbiguityType.temporal:       return "Temporal";
      case AmbiguityType.factual:        return "Factual";
      case AmbiguityType.relational:     return "Relational";
      case AmbiguityType.scope:          return "Scope";
      case AmbiguityType.none:           return "None";
    }
  }
  Color get color {
    switch (this) {
      case AmbiguityType.jurisdictional: return const Color(0xFF2196F3);
      case AmbiguityType.role:           return const Color(0xFF9C27B0);
      case AmbiguityType.temporal:       return const Color(0xFFFF9800);
      case AmbiguityType.factual:        return const Color(0xFFF44336);
      case AmbiguityType.relational:     return const Color(0xFF009688);
      case AmbiguityType.scope:          return const Color(0xFF607D8B);
      case AmbiguityType.none:           return const Color(0xFF4CAF50);
    }
  }
}

/* ════════════════════════════════════════════════
   MODELS
   ════════════════════════════════════════════════ */
class AmbiguityEvent {
  final String originalQuery;
  final AmbiguityType type;
  final String clarifyingQuestion;
  final String? userResponse;
  final bool resolved;
  final DateTime timestamp;
  AmbiguityEvent({
    required this.originalQuery, required this.type,
    required this.clarifyingQuestion, this.userResponse,
    this.resolved = false, DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
  AmbiguityEvent copyWith({String? userResponse, bool? resolved}) => AmbiguityEvent(
    originalQuery: originalQuery, type: type,
    clarifyingQuestion: clarifyingQuestion,
    userResponse: userResponse ?? this.userResponse,
    resolved: resolved ?? this.resolved, timestamp: timestamp,
  );
}

class ChatModel {
  String msg;
  final int chatIndex;
  final bool isClarification;
  final AmbiguityType? ambiguityType;
  ChatModel({required this.msg, required this.chatIndex,
    this.isClarification = false, this.ambiguityType});
}

class LegalAssumptions {
  String jurisdiction, lawType, userRole;
  bool isLegal;
  LegalAssumptions({
    required this.jurisdiction,
    required this.lawType,
    required this.userRole,
    this.isLegal = true,
  });
  Map<String, String> toMap() => {"Jurisdiction": jurisdiction, "Law Type": lawType, "User Role": userRole};
}

class AmbiguityResult {
  final bool isAmbiguous;
  final AmbiguityType type;
  final String? clarifyingQuestion;
  const AmbiguityResult({required this.isAmbiguous,
    this.type = AmbiguityType.none, this.clarifyingQuestion});
}

/* ════════════════════════════════════════════════
   METRICS
   ════════════════════════════════════════════════ */
class LexoraMetrics {
  int totalQueries = 0, ambiguousQueries = 0, resolvedAmbiguities = 0,
      totalClarificationRounds = 0, assumptionsCorrected = 0;
  Map<AmbiguityType, int> ambiguityTypeCount = {for (var t in AmbiguityType.values) t: 0};
  List<AmbiguityEvent> events = [];
  double get ambiguityDetectionRate => totalQueries == 0 ? 0 : ambiguousQueries / totalQueries;
  double get ambiguityResolutionRate => ambiguousQueries == 0 ? 0 : resolvedAmbiguities / ambiguousQueries;
  double get avgClarificationRounds => ambiguousQueries == 0 ? 0 : totalClarificationRounds / ambiguousQueries;
  double get clarificationEfficiency => totalClarificationRounds == 0 ? 0 : resolvedAmbiguities / totalClarificationRounds;
}

/* ════════════════════════════════════════════════
   CHAT PROVIDER
   ════════════════════════════════════════════════ */
class ChatProvider with ChangeNotifier {
  final List<ChatModel> chatList = [];
  LegalAssumptions? currentAssumptions;
  bool assumptionsConfirmed = false;
  bool isStreaming = false;
  bool stopRequested = false;
  String _clarificationContext = "";
  int _clarificationRoundsUsed = 0;
  static const int _maxClarificationRounds = 2;
  bool _awaitingClarification = false;
  bool get awaitingClarification => _awaitingClarification;
  String _originalQuery = "";
  String _lastClarifyingQuestion = "";
  AmbiguityType _lastAmbiguityType = AmbiguityType.none;
  final LexoraMetrics metrics = LexoraMetrics();
  AmbiguityEvent? _currentAmbiguityEvent;
  List<ChatModel> get getChatList => chatList;

  /* ── Public helpers ─────────────────────────── */
  bool isGreeting(String input) => _isGreeting(input);
  bool isCasualChat(String input) => _isCasualChat(input);
  bool isFormattingInstruction(String input) => _isFormattingInstruction(input);
  bool isTheoreticalQuery(String input) => _isTheoretical(input);

  void confirmAssumptions({LegalAssumptions? corrected}) {
    if (corrected != null) {
      currentAssumptions = corrected;
      metrics.assumptionsCorrected++;
    }
    assumptionsConfirmed = true;
    notifyListeners();
  }

  void clearChat() {
    chatList.clear();
    _clarificationContext = "";
    _clarificationRoundsUsed = 0;
    _awaitingClarification = false;
    _originalQuery = "";
    _lastClarifyingQuestion = "";
    _lastAmbiguityType = AmbiguityType.none;
    _currentAmbiguityEvent = null;
    assumptionsConfirmed = false;
    currentAssumptions = null;
    notifyListeners();
  }

  void addUserMessage({required String msg}) {
    chatList.add(ChatModel(msg: msg, chatIndex: 0));
    notifyListeners();
  }

  void addBotMessage(String msg,
      {bool isClarification = false, AmbiguityType? ambiguityType}) {
    chatList.add(ChatModel(
      msg: msg,
      chatIndex: 1,
      isClarification: isClarification,
      ambiguityType: ambiguityType,
    ));
    notifyListeners();
  }

  void stopStreaming() {
    stopRequested = true;
    isStreaming = false;
    notifyListeners();
  }

  /* ══════════════════════════════════════════════
     DETECTORS
     ══════════════════════════════════════════════ */
  bool _isGreeting(String input) {
    final lower = input.toLowerCase().trim().replaceAll(RegExp(r"['']"), '');
    // Only collapse repeats of 3+ (e.g. "heyyy"->"hey") to avoid mangling
    // legitimate double letters in words like "hello" or "good"
    final collapsed = lower.replaceAllMapped(
      RegExp(r'(.)\1{2,}'),
          (m) => m.group(1)!,
    );
    // Separately handle the common "hii" (double i) case explicitly,
    // since collapsing 2+ globally would break "hello"/"good"/"see"
    final hiiNormalized = collapsed.replaceFirst(RegExp(r'^hii+\b'), 'hi');

    return [
      RegExp(r'^(hi|hey|hello|howdy|sup|yo)\s*(there|lex|lexora|friend|bot|buddy)?[\.!?\s]*$'),
      RegExp(r'^(hola|bonjour|namaste|vanakkam|salut|ciao|hallo|ola|merhaba|salam|shalom|konnichiwa|nihao|aloha|sawadee|annyeong)\s*(there|lex|lexora|friend|bot|buddy)?[\.!?\s]*$'),
      RegExp(r'^good\s*(morning|afternoon|evening|night|day)[\.!?\s,]*$'),
      RegExp(r'^whats?\s*up[\.!?\s]*$'),
      RegExp(r'^lex(ora)?[\.!?\s]*$'),
    ].any((p) => p.hasMatch(collapsed) || p.hasMatch(hiiNormalized));
  }

  bool _isCasualChat(String input) {
    final lower = input.toLowerCase().trim().replaceAll(RegExp(r"['']"), '');
    return [
      RegExp(r'^(okay|ok)?[\s,]*(thank(s| you)?|thx|ty|tq|cheers)\s*(so much|a lot|very much|a ton|a bunch)?[\.!?\s]*$'),
      RegExp(r'^(great|awesome|perfect|got it|noted|understood|alright|cool|nice|wow|amazing|wonderful|brilliant)[\.!?\s]*$'),
      RegExp(r'^(ok|okay|sure|fine|yep|yup|yeah|nope|nah)[\.!?\s]*$'),
      RegExp(r'^(bye|goodbye|see you|see ya|later|cya|take care|farewell)[\.!?\s]*$'),
      RegExp(r'^(hmm+|oh|ah+|i see|makes sense)[\.!?\s,]*(thank(s| you)?)?[\.!?\s]*$'),
      RegExp(r'^no\s*(problem|worries|issue)?[\.!?\s]*$'),
    ].any((p) => p.hasMatch(lower));
  }

  bool _isFormattingInstruction(String input) {
    final lower = input.toLowerCase().trim().replaceAll(RegExp(r"['']"), '');
    return [
      RegExp(r'\bin\s*(\d+|one|two|three|four|five)\s*(point|points|line|lines|step|steps|word|words)\b'),
      RegExp(r'\bin\s*(very\s+)?(short|brief|one line|1 line|simple|points|bullets)\b'),
      RegExp(r'\b(answer|give|explain|tell|show|write)\s+(it\s+|me\s+)?in\s+(very\s+)?(\d+|short|brief|simple|one|two|three|bullet|point)\b'),
      RegExp(r'\b(summarize|simplify|shorten|rephrase|explain simply|tldr)\b'),
      RegExp(r'\b(one liner|1 liner|give short|make it short|keep it short|very short)\b'),
      RegExp(r'\b(shorter|simpler|clearer|more simply|in brief|to the point|concise)\b'),
      RegExp(r'\b(\d+)\s*(points?|bullets?|lines?|steps?)\b'),
      RegExp(r'^(short|brief|simple|1 line|one line|summarize|explain again|points|bullets|shorter|simpler|very short)$'),
    ].any((p) => p.hasMatch(lower));
  }

  bool _isTheoretical(String input) {
    final lower = input.toLowerCase().trim().replaceAll(RegExp(r"['']"), '');
    // First-person practical situations are NEVER theoretical
    final practicalMarkers = [
      RegExp(r'\b(my|me|our|we)\b'),
      RegExp(r'\bim\b|\bive\b|\bid\b'),
      RegExp(r'\bmy (employer|landlord|partner|spouse|boss|neighbour|neighbor|employee|tenant|wife|husband|father|mother|brother|sister|friend|colleague|company|business)\b'),
      RegExp(r'\bsomeone (attacked|hit|fired|cheated|stole|harassed|assaulted|threatened)\b'),
      RegExp(r'\bi was\b|\bi am\b|\bi have\b|\bi need\b|\bi want\b'),
    ];
    if (practicalMarkers.any((p) => p.hasMatch(lower))) return false;

    return [
      RegExp(r'^what (is|are|was|were|does|did) (a |an |the )?\w'),
      RegExp(r'^who (is|are|was|were)\b'),
      RegExp(r'^why (is|are|was|were|do|does|did)\b'),
      RegExp(r'^how (does|do|did|is|are|was|were|can|should)\b'),
      RegExp(r'^define\b'),
      RegExp(r'\bdifference between\b'),
      RegExp(r'^explain\b'),
      RegExp(r'^what happens when\b'),
      RegExp(r'^what is meant by\b'),
      RegExp(r'^can a (person|minor|company|court|judge|lawyer|police|citizen)\b'),
      RegExp(r'^which (law|act|section|doctrine|court|rule|article)\b'),
      RegExp(r'^when (is|are|was|were|can|should|do|does)\b'),
      RegExp(r'^is it (legal|illegal|valid|invalid|allowed|permitted|possible)\b'),
    ].any((p) => p.hasMatch(lower));
  }

  bool _isMetaQuestion(String input) {
    final lower = input.toLowerCase().trim().replaceAll(RegExp(r"['']"), '');
    return [
      RegExp(r'\bwhat (do you|do u|did you) mean\b'),
      RegExp(r'\bwhat does .{2,40} mean\b'),
      RegExp(r'\b(explain|clarify) (that|this|what you mean|what you asked)\b'),
      RegExp(r'\b(i dont|i do not|i don) (understand|get it|follow)\b'),
      RegExp(r'\b(confused|unclear|not sure what you mean|lost me)\b'),
      RegExp(r'\b(in simple|simpler|easy|plain|layman)\s*(terms|words|english|language)\b'),
      RegExp(r'\b(ask|explain|say|rephrase)\s*(me|it|again)?\s*(in simple|simply|differently|in easy|more simply)\b'),
      RegExp(r'^(huh|sorry|pardon)\s*[?\.!]*$'),
      RegExp(r'\bask me in simple\b'),
    ].any((p) => p.hasMatch(lower));
  }

  static final RegExp jurisdictionRegex = RegExp(
    r'\b(india|tamil nadu|kerala|karnataka|maharashtra|gujarat|rajasthan|'
    r'andhra pradesh|telangana|west bengal|uttar pradesh|madhya pradesh|'
    r'bihar|odisha|assam|punjab|haryana|himachal pradesh|goa|jharkhand|'
    r'chhattisgarh|uttarakhand|delhi|mumbai|bengaluru|bangalore|chennai|'
    r'kolkata|hyderabad|pune|ahmedabad|surat|'
    r'uk|united kingdom|england|scotland|wales|'
    r'usa|united states|us|california|new york|texas|florida|'
    r'australia|canada|ontario|british columbia|'
    r'germany|france|italy|spain|singapore|malaysia|'
    r'uae|united arab emirates|dubai|pakistan|bangladesh|sri lanka|nepal|'
    r'nigeria|kenya|south africa|china|japan|south korea|new zealand|ireland)\b',
    caseSensitive: false,
  );

  bool _hasJurisdiction(String text) => jurisdictionRegex.hasMatch(text);

  /* ══════════════════════════════════════════════
     AMBIGUITY DETECTION
     ══════════════════════════════════════════════ */
  Future<AmbiguityResult> _detectAmbiguity(String queryToAnalyse) async {
    final url = "$baseUrl/gemini-2.5-flash-lite:generateContent?key=$apiKey";

    final contextSection = _clarificationContext.isEmpty
        ? "None"
        : _clarificationContext;

    final promptText = "You are a legal query analyst for Lexora AI.\n\n"
        "Decide if ONE specific clarification is needed before answering.\n\n"
        "Clarification round: $_clarificationRoundsUsed / $_maxClarificationRounds\n\n"
        "Context so far (NEVER ask about anything here):\n"
        "---\n$contextSection\n---\n\n"
        "Original query: \"$queryToAnalyse\"\n\n"
        "AMBIGUITY TYPES:\n"
        "- jurisdictional: Country/state unknown, significantly changes answer\n"
        "- role: Who the user is in this situation is unclear\n"
        "- temporal: When something happened is critical and unknown\n"
        "- factual: A key specific fact is missing\n"
        "- relational: Relationship between people unclear\n"
        "- scope: Query too broad to answer usefully\n"
        "- none: Has enough info to answer\n\n"
        "ABSOLUTE RULES:\n"
        "1. If context already has jurisdiction/location AND this question is jurisdictional, return ambiguous false.\n"
        "2. If context has jurisdiction but query still needs factual/role/temporal details, ask for them.\n"
        "3. If clarification rounds >= 2, ALWAYS return ambiguous false and answer with what you have.\n"
        "4. NEVER EVER ask the user to state, repeat, or rephrase their original question - it is already known.\n"
        "5. NEVER ask what is your legal question or what situation you need help with - FORBIDDEN.\n"
        "6. Greetings, formatting instructions, theoretical questions are not ambiguous.\n"
        "7. NEVER ask about something already in the context above.\n"
        "8. Only ask if ONE specific missing detail would significantly improve the answer.\n"
        "9. Ask ONE short plain-English question only.\n\n"
        "Return ONLY valid JSON, no markdown:\n"
        "Not ambiguous: {\"ambiguous\": false, \"type\": \"none\"}\n"
        "Ambiguous: {\"ambiguous\": true, \"type\": \"<type>\", \"question\": \"<one question>\"}\n\n"
        "GOOD examples:\n"
        "\"my landlord won't return deposit\" + no jurisdiction -> {\"ambiguous\": true, \"type\": \"jurisdictional\", \"question\": \"Which country and state is the rental property in?\"}\n"
        "\"my partner won't share profits\" + no relationship info -> {\"ambiguous\": true, \"type\": \"relational\", \"question\": \"Is this a business partner or your spouse/life partner?\"}\n"
        "\"I was in an accident\" + jurisdiction known -> {\"ambiguous\": true, \"type\": \"factual\", \"question\": \"Was this a road accident, workplace accident, or something else?\"}\n"
        "\"can I still sue\" -> {\"ambiguous\": true, \"type\": \"temporal\", \"question\": \"When did the incident you want to sue over happen?\"}";

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            {
              "role": "user",
              "parts": [{"text": promptText}]
            }
          ]
        }),
      );

      if (res.statusCode != 200) {
        return const AmbiguityResult(isAmbiguous: false);
      }

      final jsonBody = jsonDecode(res.body);
      final raw = jsonBody["candidates"]?[0]?["content"]?["parts"]?[0]?["text"] ?? "{}";
      final cleaned = raw
          .replaceAll("```json", "")
          .replaceAll("```", "")
          .trim();
      final Map<String, dynamic> data = jsonDecode(cleaned);

      if (data["ambiguous"] == true) {
        final typeStr = data["type"] as String? ?? "factual";
        final type = AmbiguityType.values.firstWhere(
              (t) => t.name == typeStr,
          orElse: () => AmbiguityType.factual,
        );
        final question = data["question"] as String?;

        if (question != null) {
          final q = question.toLowerCase();
          final forbidden = [
            "what is your legal question",
            "what situation",
            "what do you need help with",
            "what is the specific",
            "please state your",
            "please tell me your",
            "what are you asking",
            "what would you like",
          ];
          if (forbidden.any((f) => q.contains(f))) {
            return const AmbiguityResult(isAmbiguous: false);
          }
        }

        return AmbiguityResult(
          isAmbiguous: true,
          type: type,
          clarifyingQuestion: question,
        );
      }

      return const AmbiguityResult(isAmbiguous: false);
    } catch (_) {
      return const AmbiguityResult(isAmbiguous: false);
    }
  }

  /* ══════════════════════════════════════════════
     ASSUMPTION INFERENCE
     ══════════════════════════════════════════════ */
  Future<LegalAssumptions> fetchAssumptionsFromGemini(String userInput) async {
    final url = "$baseUrl/gemini-2.5-flash:generateContent?key=$apiKey";
    final promptText =
        "Analyze this user query for a legal assistant app.\n\n"
        "Query: \"$userInput\"\n\n"
        "Step 1: Decide if this query is asking about a LEGAL matter "
        "(law, rights, contracts, disputes, crime, property, employment, "
        "family law, consumer protection, court procedures, etc.) "
        "OR if it is about something else entirely (health, pets, cooking, "
        "relationships advice unrelated to law, technology, weather, "
        "general life advice, home repair, etc.)\n\n"
        "Step 2: If it IS legal, infer the most likely jurisdiction, "
        "area of law, and user role.\n\n"
        "Return ONLY valid JSON with no markdown or explanation:\n"
        "{\"is_legal\": true, \"jurisdiction\": \"India\", \"law_type\": \"Employment Law\", \"user_role\": \"Employee\"}\n\n"
        "If NOT legal, return:\n"
        "{\"is_legal\": false, \"jurisdiction\": \"\", \"law_type\": \"\", \"user_role\": \"\"}\n\n"
        "Examples:\n"
        "\"my cat is not eating, what to do\" -> {\"is_legal\": false, \"jurisdiction\": \"\", \"law_type\": \"\", \"user_role\": \"\"}\n"
        "\"my bathroom pipe is broken\" -> {\"is_legal\": false, \"jurisdiction\": \"\", \"law_type\": \"\", \"user_role\": \"\"}\n"
        "\"my landlord won't fix the broken pipe\" -> {\"is_legal\": true, \"jurisdiction\": \"Unknown\", \"law_type\": \"Property Law\", \"user_role\": \"Tenant\"}\n"
        "\"my employer fired me\" -> {\"is_legal\": true, \"jurisdiction\": \"Unknown\", \"law_type\": \"Employment Law\", \"user_role\": \"Employee\"}";

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            {
              "role": "user",
              "parts": [{"text": promptText}]
            }
          ]
        }),
      );

      if (res.statusCode != 200) {
        // On failure, default to treating as legal so user isn't blocked unfairly
        return LegalAssumptions(
            jurisdiction: "Unknown", lawType: "Unknown", userRole: "Unknown", isLegal: true);
      }

      final jsonBody = jsonDecode(res.body);
      final text =
          jsonBody["candidates"]?[0]?["content"]?["parts"]?[0]?["text"] ??
              "{}";

      try {
        final data = jsonDecode(
            text.replaceAll("```json", "").replaceAll("```", "").trim());
        final isLegal = data["is_legal"] != false; // default true if missing
        return LegalAssumptions(
          jurisdiction: data["jurisdiction"]?.toString().isNotEmpty == true
              ? data["jurisdiction"] : "Unknown",
          lawType: data["law_type"]?.toString().isNotEmpty == true
              ? data["law_type"] : "Unknown",
          userRole: data["user_role"]?.toString().isNotEmpty == true
              ? data["user_role"] : "Unknown",
          isLegal: isLegal,
        );
      } catch (_) {
        return LegalAssumptions(
            jurisdiction: "Unknown", lawType: "Unknown", userRole: "Unknown", isLegal: true);
      }
    } catch (_) {
      return LegalAssumptions(
          jurisdiction: "Unknown", lawType: "Unknown", userRole: "Unknown", isLegal: true);
    }
  }

  /* ══════════════════════════════════════════════
     CONFIDENCE SCORE
     ══════════════════════════════════════════════ */
  ({int score, String label, Color color}) calculateConfidence(
      {required String reply}) {
    int score = 65; // Lower base — must earn higher scores through evidence

    // ── User-confirmed context ────────────────────────────────────────
    // Reduced per-round bonus so multiple signals are needed for Very High
    score += (_clarificationRoundsUsed * 5).clamp(0, 15);
    if (assumptionsConfirmed) score += 7;
    if (metrics.assumptionsCorrected > 0) score += 5;

    // ── Specific legal citation quality ───────────────────────────────
    // Full citation: "Section X of the Y Act" — highest value
    final fullCitations = RegExp(
      r'\bSection\s+\d+[A-Z]?\s+of\s+the\s+[\w\s]+Act\b',
      caseSensitive: false,
    ).allMatches(reply).length;
    score += (fullCitations * 4).clamp(0, 12);

    // Partial citation: "Section X" alone — moderate value
    final partialCitations = RegExp(
      r'\b(Section|Article|Rule|Clause|Schedule)\s+\d+[A-Z]?\b',
      caseSensitive: false,
    ).allMatches(reply).length;
    final netPartial = (partialCitations - fullCitations).clamp(0, 999);
    score += (netPartial * 1).clamp(0, 6);

    // Named Acts/Codes — "Negotiable Instruments Act", "IPC", etc.
    final namedActs = RegExp(
      r'\b[\w\s]+ (Act|Code|Rules|Regulations|Ordinance)\s*(,\s*\d{4})?\b',
      caseSensitive: false,
    ).allMatches(reply).length;
    score += (namedActs * 1).clamp(0, 6);

    // Specific years indicate precise citation (e.g., 1881, 2019)
    final legalYears = RegExp(r'\b(1[0-9]{3}|20[0-9]{2})\b')
        .allMatches(reply).length;
    score += legalYears.clamp(0, 4);

    // ── Answer thoroughness ───────────────────────────────────────────
    if (reply.length > 1000) score += 4;
    else if (reply.length > 600) score += 2;
    else if (reply.length > 300) score += 1;

    // ── Legal hedging — accurate caution, not penalised lightly ──────
    // Only penalise answers with 5+ hedge words (excessive uncertainty)
    final hedgeCount = RegExp(
      r'\b(may|might|possibly|could|generally|typically|usually|often|'
      r'in most cases|subject to|depending on|it depends)\b',
      caseSensitive: false,
    ).allMatches(reply).length;
    if (hedgeCount >= 5) {
      score -= (hedgeCount - 4) * 2;
    }

    score = score.clamp(60, 97);

    if (score >= 90) {
      return (score: score, label: "Very High", color: const Color(0xFF4CAF50));
    } else if (score >= 80) {
      return (score: score, label: "High",      color: const Color(0xFF8BC34A));
    } else if (score >= 70) {
      return (score: score, label: "Medium",    color: const Color(0xFFFFC107));
    } else {
      return (score: score, label: "Low",       color: const Color(0xFFFF5722));
    }
  }

  /* ══════════════════════════════════════════════
     HELPERS
     ══════════════════════════════════════════════ */
  List<Map<String, dynamic>> _buildMemory() {
    final start = chatList.length > 10 ? chatList.length - 10 : 0;
    return chatList.sublist(start).map((m) {
      return {
        "role": m.chatIndex == 0 ? "user" : "model",
        "parts": [
          {"text": m.msg}
        ],
      };
    }).toList();
  }

  Future<void> _typewriter(String fullText) async {
    if (chatList.isEmpty || chatList.last.chatIndex != 1) {
      addBotMessage("");
    }
    chatList.last.msg = "";
    notifyListeners();
    stopRequested = false;
    await _animateText(fullText, checkStop: true);
  }

  Future<void> _typewriterInPlace(String fullText) async {
    chatList.last.msg = "";
    notifyListeners();
    await _animateText(fullText, checkStop: false);
  }

  // Animates text over a fixed total duration (regardless of length) by
  // batching multiple characters per frame. Short texts finish almost
  // instantly; long texts still complete within ~3-5 seconds.
  Future<void> _animateText(String fullText, {required bool checkStop}) async {
    final int totalLength = fullText.length;
    if (totalLength == 0) return;

    // Target total animation time: scales gently with length, capped low/high
    final int targetMs = (800 + totalLength * 3).clamp(400, 4500);
    const int frameIntervalMs = 16; // ~60fps
    final int totalFrames = (targetMs / frameIntervalMs).ceil();
    final int charsPerFrame = (totalLength / totalFrames).ceil().clamp(1, totalLength);

    int index = 0;
    while (index < totalLength) {
      if (checkStop && stopRequested) break;
      final int next = (index + charsPerFrame).clamp(0, totalLength);
      chatList.last.msg = fullText.substring(0, next);
      notifyListeners();
      index = next;
      if (index < totalLength) {
        await Future.delayed(const Duration(milliseconds: frameIntervalMs));
      }
    }
    // Ensure full text is set even if loop exits early due to rounding
    if (!checkStop || !stopRequested) {
      chatList.last.msg = fullText;
      notifyListeners();
    }
  }

  /* ══════════════════════════════════════════════
     SEND MESSAGE
     ══════════════════════════════════════════════ */
  Future<void> sendMessage(String userInput,
      {bool isFollowUp = false}) async {
    if (isStreaming) return;

    // 1. Greeting
    if (_isGreeting(userInput)) {
      addUserMessage(msg: userInput);
      await _generateAnswer(
          originalQuery: userInput, mode: AnswerMode.greeting);
      return;
    }

    // 2. Casual chat
    if (_isCasualChat(userInput)) {
      addUserMessage(msg: userInput);
      await _generateAnswer(
          originalQuery: userInput, mode: AnswerMode.greeting);
      return;
    }

    // 3. Meta-question (user confused about Lexora's clarification)
    if (_awaitingClarification && _isMetaQuestion(userInput)) {
      addUserMessage(msg: userInput);
      await _handleMetaQuestion(userInput);
      return;
    }

    // 4. Formatting instruction
    if (_isFormattingInstruction(userInput)) {
      addUserMessage(msg: userInput);

      // No prior legal query exists — nothing to reformat
      if (_originalQuery.isEmpty) {
        addBotMessage("");
        await _typewriter(
          "I don't have a previous answer to reformat yet. Please ask a legal question first!",
        );
        return;
      }

      _awaitingClarification = false;
      _clarificationContext += "\nFormatting request: $userInput";
      await _generateAnswer(
        originalQuery: _originalQuery,
        mode: AnswerMode.legal,
      );
      return;
    }

    // 5. Theoretical question (only when NOT awaiting clarification)
    if (!_awaitingClarification && _isTheoretical(userInput)) {
      addUserMessage(msg: userInput);
      _originalQuery = userInput;
      _clarificationContext = "";
      _clarificationRoundsUsed = 0;
      _awaitingClarification = false;
      metrics.totalQueries++;
      await _generateAnswer(
          originalQuery: userInput, mode: AnswerMode.legal);
      return;
    }

    // 6. Follow-up answer
    if (isFollowUp) {
      addUserMessage(msg: userInput);
      _clarificationContext += "\nUser answered: $userInput";
      if (_currentAmbiguityEvent != null) {
        final idx = metrics.events.indexOf(_currentAmbiguityEvent!);
        if (idx >= 0) {
          metrics.events[idx] = _currentAmbiguityEvent!.copyWith(
            userResponse: userInput,
            resolved: true,
          );
          metrics.resolvedAmbiguities++;
        }
        _currentAmbiguityEvent = null;
      }
    } else {
      // 7. Fresh practical query
      _originalQuery = userInput;
      _clarificationContext = "";
      _clarificationRoundsUsed = 0;
      _awaitingClarification = false;
      metrics.totalQueries++;
      addUserMessage(msg: userInput);

      if (assumptionsConfirmed && currentAssumptions != null) {
        final j = currentAssumptions!.jurisdiction;
        final l = currentAssumptions!.lawType;
        final r = currentAssumptions!.userRole;
        if (j.isNotEmpty && j != "Unknown") {
          _clarificationContext += "Jurisdiction: $j. ";
        }
        if (l.isNotEmpty && l != "Unknown") {
          _clarificationContext += "Law Type: $l. ";
        }
        if (r.isNotEmpty && r != "Unknown") {
          _clarificationContext += "User Role: $r. ";
        }
      }

      if (_hasJurisdiction(userInput)) {
        final match = jurisdictionRegex.firstMatch(userInput);
        if (match != null) {
          _clarificationContext +=
          "Location from query: ${match.group(0)}. ";
        }
      }
    }

    // Ambiguity check
    final bool maxRoundsReached =
        _clarificationRoundsUsed >= _maxClarificationRounds;

    if (!maxRoundsReached) {
      isStreaming = true;
      notifyListeners();

      final ambiguity = await _detectAmbiguity(
        isFollowUp
            ? "$_originalQuery\n\nContext: $_clarificationContext"
            : userInput,
      );

      isStreaming = false;
      notifyListeners();

      final bool skipJurisdictional =
          ambiguity.type == AmbiguityType.jurisdictional &&
              _hasJurisdiction(_clarificationContext);

      if (ambiguity.isAmbiguous &&
          ambiguity.clarifyingQuestion != null &&
          !skipJurisdictional) {
        _clarificationRoundsUsed++;
        metrics.totalClarificationRounds++;

        if (!isFollowUp) {
          metrics.ambiguousQueries++;
          metrics.ambiguityTypeCount[ambiguity.type] =
              (metrics.ambiguityTypeCount[ambiguity.type] ?? 0) + 1;
        }

        _lastClarifyingQuestion = ambiguity.clarifyingQuestion!;
        _lastAmbiguityType = ambiguity.type;
        _currentAmbiguityEvent = AmbiguityEvent(
          originalQuery: _originalQuery,
          type: ambiguity.type,
          clarifyingQuestion: ambiguity.clarifyingQuestion!,
        );
        metrics.events.add(_currentAmbiguityEvent!);

        addBotMessage("",
            isClarification: true, ambiguityType: ambiguity.type);
        await _typewriterInPlace(ambiguity.clarifyingQuestion!);
        _awaitingClarification = true;
        notifyListeners();
        return;
      }
    }

    _awaitingClarification = false;
    await _generateAnswer(
        originalQuery: _originalQuery, mode: AnswerMode.legal);
  }

  /* ══════════════════════════════════════════════
     META-QUESTION HANDLER
     ══════════════════════════════════════════════ */
  Future<void> _handleMetaQuestion(String userInput) async {
    if (isStreaming) return;
    isStreaming = true;
    notifyListeners();

    final url = "$baseUrl/gemini-2.5-flash:generateContent?key=$apiKey";
    final promptText =
        "You are Lexora, a friendly AI legal assistant.\n\n"
        "You asked the user this clarification question: \"$_lastClarifyingQuestion\"\n"
        "The user responded with: \"$userInput\" meaning they did not understand.\n\n"
        "Your task:\n"
        "1. Apologize briefly (one sentence) for the confusing question.\n"
        "2. Re-explain what you were asking in the simplest possible everyday language. No legal jargon.\n"
        "3. Give 2-3 short example answers so the user knows what type of response you need.\n"
        "4. End with the simplified question.\n\n"
        "Keep it warm, very simple, and brief.";

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            {
              "role": "user",
              "parts": [{"text": promptText}]
            }
          ]
        }),
      );

      String reply =
          "Sorry for the confusion! Let me ask that more simply.";
      if (res.statusCode == 200) {
        final jsonBody = jsonDecode(res.body);
        final text =
            jsonBody["candidates"]?[0]?["content"]?["parts"]?[0]?["text"] ??
                "";
        if (text.isNotEmpty) reply = text;
      }

      addBotMessage("",
          isClarification: true, ambiguityType: _lastAmbiguityType);
      await _typewriterInPlace(reply);
      _awaitingClarification = true;
      isStreaming = false;
      notifyListeners();
    } catch (_) {
      _awaitingClarification = true;
      isStreaming = false;
      notifyListeners();
    }
  }

  /* ══════════════════════════════════════════════
     DECLINE NON-LEGAL QUERY
     Called from chat_screen when Gemini classifies query as non-legal.
     Has full typewriter animation for visual consistency.
     ══════════════════════════════════════════════ */
  Future<void> declineNonLegalQuery(String userInput) async {
    if (isStreaming) return;
    addUserMessage(msg: userInput);
    isStreaming = true;
    stopRequested = false;
    notifyListeners();
    addBotMessage("");
    await _typewriter(
      "Sorry, I can only help with legal questions. Feel free to ask me about your legal rights, contracts, disputes, or any law-related matter!",
    );
    isStreaming = false;
    notifyListeners();
  }

  /* ══════════════════════════════════════════════
     GENERATE ANSWER
     ══════════════════════════════════════════════ */
  Future<void> _generateAnswer({
    required String originalQuery,
    required AnswerMode mode,
  }) async {
    if (isStreaming) return;
    isStreaming = true;
    stopRequested = false;
    notifyListeners();
    addBotMessage("");

    final String promptText;

    if (mode == AnswerMode.greeting) {
      promptText =
      "You are Lexora, a friendly AI legal assistant. Respond naturally in 1-2 sentences.\n"
          "User said: \"$originalQuery\"\n"
          "- Greeting (hi/hello/hola/vanakkam/namaste/bonjour etc.) -> Welcome warmly, invite a legal question. If non-English, acknowledge warmly.\n"
          "- Thank you / thanks / got it / okay -> You are welcome! Let me know if you have more legal questions.\n"
          "- Goodbye / bye -> Take care! Feel free to return anytime you need legal guidance.\n"
          "- Yes/No alone -> Gently ask what they mean.\n"
          "- Other casual messages -> Respond warmly and briefly.\n"
          "Never say Sorry, I can only help with legal questions for greetings or thanks.";
    } else {
      final jurisdiction =
      (currentAssumptions?.jurisdiction != null &&
          currentAssumptions!.jurisdiction != "Unknown")
          ? currentAssumptions!.jurisdiction
          : jurisdictionRegex
          .firstMatch(_clarificationContext)
          ?.group(0) ??
          "Not specified";

      // Extract the most recent formatting request (if any) so it's
      // explicitly honoured, while excluding it from the general context
      final formattingMatches =
      RegExp(r'Formatting request:\s*([^\n]*)').allMatches(_clarificationContext);
      final latestFormattingRequest =
      formattingMatches.isNotEmpty ? formattingMatches.last.group(1)?.trim() : null;

      final cleanContext = _clarificationContext
          .replaceAll(RegExp(r'Formatting request:[^\n]*'), '')
          .replaceAll('\n', ' ')
          .trim();

      final formattingInstruction =
      (latestFormattingRequest != null && latestFormattingRequest.isNotEmpty)
          ? "\nIMPORTANT FORMATTING REQUEST FROM USER: \"$latestFormattingRequest\" — you MUST follow this instruction exactly (e.g. if they asked for short/brief/summary, keep the answer very concise; if they asked for N points, give exactly that).\n"
          : "";

      promptText =
      "You are Lexora, an AI legal assistant specialized in law and court procedures.\n\n"
          "INSTRUCTIONS:\n"
          "- Answer precisely using ALL confirmed context.\n"
          "- Use numbered points and clear formatting.\n"
          "- Cite specific laws, acts, sections, or rules wherever applicable.\n"
          "- Use simple language a non-lawyer can understand.\n"
          "- Start directly with the answer. Do NOT restate the question.\n"
          "- Do NOT say I understand you are asking or Based on the information provided.\n"
          "$formattingInstruction"
          "- If unrelated to law: Sorry, I can only help with legal questions.\n\n"
          "Confirmed jurisdiction: $jurisdiction\n"
          "Law Type: ${currentAssumptions?.lawType ?? "General Law"}\n"
          "User Role: ${currentAssumptions?.userRole ?? "Not specified"}\n\n"
          "Context from clarifications:\n"
          "${cleanContext.isEmpty ? "No additional context." : cleanContext}\n\n"
          "User query: $originalQuery";
    }

    final url = "$baseUrl/gemini-2.5-flash:generateContent?key=$apiKey";

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            ..._buildMemory(),
            {
              "role": "user",
              "parts": [{"text": promptText}]
            }
          ]
        }),
      );

      if (res.statusCode != 200) {
        chatList.last.msg =
        "Lexora is temporarily unavailable. Please try again in a moment.";
        isStreaming = false;
        _awaitingClarification = false;
        notifyListeners();
        return;
      }

      final jsonBody = jsonDecode(res.body);
      String reply = "";
      final parts = jsonBody["candidates"]?[0]?["content"]?["parts"];
      if (parts is List) {
        for (var p in parts) {
          if (p["text"] is String) reply += p["text"] as String;
        }
      }

      reply = reply.isEmpty
          ? "Sorry, I could not generate a response."
          : reply;

      if (mode == AnswerMode.legal &&
          (_clarificationRoundsUsed > 0 ||
              assumptionsConfirmed ||
              reply.length > 200)) {
        final conf = calculateConfidence(reply: reply);
        final colorHex = conf.color
            .toARGB32()
            .toRadixString(16)
            .padLeft(8, '0')
            .toUpperCase();
        reply +=
        "\n\n<<<CONFIDENCE:${conf.score}:${conf.label}:$colorHex>>>";
      }



      await _typewriter(reply);
      isStreaming = false;
      notifyListeners();
    } catch (_) {
      chatList.last.msg =
      "Something went wrong. Please check your connection and try again.";
      isStreaming = false;
      _awaitingClarification = false;
      notifyListeners();
    }
  }

  /* ══════════════════════════════════════════════
     IMAGE HANDLING
     ══════════════════════════════════════════════ */
  Future<void> handleImageReply(String base64Image) async {
    if (isStreaming) return;
    isStreaming = true;
    stopRequested = false;
    notifyListeners();
    addBotMessage("");

    final imagePromptText =
        "Analyze this image from a legal perspective only.\n"
        "Focus on: legal rights or violations, applicable laws or regulations, "
        "court evidence, public policy, government schemes, civic infrastructure.\n"
        "If not legally relevant: Sorry, this image does not appear to have any legal relevance.\n"
        "If relevant, respond clearly in bullet points using simple language.";

    final url = "$baseUrl/gemini-2.5-flash:generateContent?key=$apiKey";

    try {
      final res = await http.post(
        Uri.parse(url),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            ..._buildMemory(),
            {
              "role": "user",
              "parts": [
                {
                  "inlineData": {
                    "mimeType": "image/jpeg",
                    "data": base64Image,
                  }
                },
                {"text": imagePromptText},
              ],
            }
          ]
        }),
      );

      if (res.statusCode != 200) {
        chatList.last.msg =
        "Lexora is temporarily unavailable. Please try again in a moment.";
        isStreaming = false;
        notifyListeners();
        return;
      }

      final jsonBody = jsonDecode(res.body);
      String reply =
          jsonBody["candidates"]?[0]?["content"]?["parts"]?[0]?["text"] ??
              "";
      reply = reply.isEmpty
          ? "Sorry, this image does not appear to have any legal relevance."
          : reply;

      await _typewriter(reply);
      isStreaming = false;
      notifyListeners();
    } catch (_) {
      chatList.last.msg =
      "Something went wrong. Please check your connection and try again.";
      isStreaming = false;
      notifyListeners();
    }
  }
}
