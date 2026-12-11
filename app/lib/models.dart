class StructureNote {
  const StructureNote({required this.issue, required this.fix, required this.why});

  final String issue;
  final String fix;
  final String why;
}

class CorrectionCard {
  const CorrectionCard({
    required this.wasFine,
    required this.naturalVersion,
    required this.notes,
    this.severity = 'none',
    this.patternCategory,
    this.patternLabel,
    this.pronunciationWord,
    this.pronunciationTip,
  });

  factory CorrectionCard.fromJson(Map<String, dynamic> json) {
    final pronunciation = json['pronunciation'] as Map<String, dynamic>?;
    return CorrectionCard(
      wasFine: json['was_fine'] as bool,
      severity: (json['severity'] as String?) ?? (json['was_fine'] == true ? 'none' : 'minor'),
      patternCategory: json['pattern_category'] as String?,
      patternLabel: json['pattern_label'] as String?,
      naturalVersion: json['natural_version'] as String,
      notes: [
        for (final note in json['structure_notes'] as List<dynamic>)
          StructureNote(
            issue: note['issue'] as String,
            fix: note['fix'] as String,
            why: note['why'] as String,
          ),
      ],
      pronunciationWord: pronunciation?['word'] as String?,
      pronunciationTip: pronunciation?['tip'] as String?,
    );
  }

  final bool wasFine;
  final String severity;
  final String? patternCategory;
  final String? patternLabel;
  final String naturalVersion;
  final List<StructureNote> notes;
  final String? pronunciationWord;
  final String? pronunciationTip;
}

class Turn {
  Turn({required this.turnId, required this.isUser, this.text = ''});

  final int turnId;
  final bool isUser;
  String text;
  CorrectionCard? card;
  bool interrupted = false;
}

enum SessionState { connecting, listening, thinking, speaking, offline }

class ModelOption {
  const ModelOption({required this.id, required this.label, required this.provider, required this.available});

  factory ModelOption.fromJson(Map<String, dynamic> json) => ModelOption(
        id: json['id'] as String,
        label: json['label'] as String,
        provider: json['provider'] as String,
        available: json['available'] as bool,
      );

  final String id;
  final String label;
  final String provider;
  final bool available;
}

class VoiceOption {
  const VoiceOption({required this.id, required this.label, required this.provider, required this.available});

  factory VoiceOption.fromJson(Map<String, dynamic> json) => VoiceOption(
        id: json['id'] as String,
        label: json['label'] as String,
        provider: json['provider'] as String,
        available: json['available'] as bool,
      );

  final String id;
  final String label;
  final String provider;
  final bool available;

  String get shortLabel => label.split(' ').first;
}

class GrammarStructure {
  const GrammarStructure({required this.pattern, required this.explanation, required this.examples});

  factory GrammarStructure.fromJson(Map<String, dynamic> json) => GrammarStructure(
        pattern: json['pattern'] as String,
        explanation: json['explanation'] as String,
        examples: [for (final item in json['examples'] as List<dynamic>) item as String],
      );

  final String pattern;
  final String explanation;
  final List<String> examples;
}

class B1StretchGuide {
  const B1StretchGuide({required this.connectors, required this.upgrades, required this.stretchPrompt});

  factory B1StretchGuide.fromJson(Map<String, dynamic> json) => B1StretchGuide(
        connectors: [for (final item in json['connectors'] as List<dynamic>) item as String],
        upgrades: [for (final item in json['upgrades'] as List<dynamic>) item as String],
        stretchPrompt: json['stretchPrompt'] as String,
      );

  final List<String> connectors;
  final List<String> upgrades;
  final String stretchPrompt;
}

class DailyScene {
  const DailyScene({
    required this.id,
    required this.title,
    required this.setting,
    required this.tutorRole,
    required this.openingQuestion,
  });

  factory DailyScene.fromJson(Map<String, dynamic> json) => DailyScene(
        id: json['id'] as String,
        title: json['title'] as String,
        setting: json['setting'] as String,
        tutorRole: json['tutorRole'] as String,
        openingQuestion: json['openingQuestion'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'setting': setting,
        'tutorRole': tutorRole,
        'openingQuestion': openingQuestion,
      };

  final String id;
  final String title;
  final String setting;
  final String tutorRole;
  final String openingQuestion;
}

class CurriculumUnit {
  const CurriculumUnit({
    required this.id,
    required this.slug,
    required this.orderIndex,
    required this.title,
    required this.cefrBand,
    required this.summary,
    required this.structures,
    required this.drillSeeds,
    required this.b1Stretch,
    required this.status,
    required this.attempts,
    this.todayScene,
  });

  factory CurriculumUnit.fromJson(Map<String, dynamic> json) {
    final rawToday = json['todayScene'] as Map<String, dynamic>?;
    final rawSeeds = json['sceneSeeds'] as List<dynamic>?;
    DailyScene? parsedScene;
    if (rawToday != null) {
      parsedScene = DailyScene.fromJson(rawToday);
    } else if (rawSeeds != null && rawSeeds.isNotEmpty) {
      parsedScene = DailyScene.fromJson(rawSeeds.first as Map<String, dynamic>);
    }
    return CurriculumUnit(
      id: json['id'] as String,
      slug: json['slug'] as String,
      orderIndex: json['orderIndex'] as int,
      title: json['title'] as String,
      cefrBand: json['cefrBand'] as String,
      summary: json['summary'] as String,
      structures: [
        for (final item in json['structures'] as List<dynamic>)
          GrammarStructure.fromJson(item as Map<String, dynamic>),
      ],
      drillSeeds: [for (final item in json['drillSeeds'] as List<dynamic>) item as String],
      b1Stretch: B1StretchGuide.fromJson(json['b1Stretch'] as Map<String, dynamic>),
      status: json['status'] as String,
      attempts: json['attempts'] as int,
      todayScene: parsedScene,
    );
  }

  final String id;
  final String slug;
  final int orderIndex;
  final String title;
  final String cefrBand;
  final String summary;
  final List<GrammarStructure> structures;
  final List<String> drillSeeds;
  final B1StretchGuide b1Stretch;
  final String status;
  final int attempts;
  final DailyScene? todayScene;
}

class ErrorPattern {
  const ErrorPattern({
    required this.id,
    required this.category,
    required this.label,
    required this.occurrences,
    required this.resolvedCount,
    this.example,
  });

  factory ErrorPattern.fromJson(Map<String, dynamic> json) => ErrorPattern(
        id: json['id'] as String,
        category: json['category'] as String,
        label: json['label'] as String,
        occurrences: json['occurrences'] as int,
        resolvedCount: json['resolvedCount'] as int,
        example: json['example'] as String?,
      );

  final String id;
  final String category;
  final String label;
  final int occurrences;
  final int resolvedCount;
  final String? example;
}

class TutorTask {
  const TutorTask({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    this.unitId,
  });

  factory TutorTask.fromJson(Map<String, dynamic> json) => TutorTask(
        id: json['id'] as String,
        unitId: json['unitId'] as String?,
        title: json['title'] as String,
        description: json['description'] as String,
        status: json['status'] as String,
      );

  final String id;
  final String? unitId;
  final String title;
  final String description;
  final String status;
}

class StudySessionSummary {
  const StudySessionSummary({
    required this.id,
    required this.unitId,
    required this.unitTitle,
    required this.turnsCount,
    required this.naturalTurns,
    required this.drillsCompleted,
    required this.reachedStretch,
    this.recapSummary,
    required this.wins,
    required this.focusNext,
    this.scene,
  });

  factory StudySessionSummary.fromJson(Map<String, dynamic> json) {
    final rawScene = json['scene'] as Map<String, dynamic>?;
    return StudySessionSummary(
      id: json['id'] as String,
      unitId: json['unitId'] as String,
      unitTitle: json['unitTitle'] as String,
      turnsCount: json['turnsCount'] as int,
      naturalTurns: json['naturalTurns'] as int,
      drillsCompleted: json['drillsCompleted'] as int,
      reachedStretch: json['reachedStretch'] as bool,
      recapSummary: json['recapSummary'] as String?,
      wins: [for (final item in (json['wins'] as List<dynamic>? ?? const [])) item as String],
      focusNext: [for (final item in (json['focusNext'] as List<dynamic>? ?? const [])) item as String],
      scene: rawScene != null ? DailyScene.fromJson(rawScene) : null,
    );
  }

  final String id;
  final String unitId;
  final String unitTitle;
  final int turnsCount;
  final int naturalTurns;
  final int drillsCompleted;
  final bool reachedStretch;
  final String? recapSummary;
  final List<String> wins;
  final List<String> focusNext;
  final DailyScene? scene;
}

class HomeSnapshot {
  const HomeSnapshot({
    required this.level,
    required this.streakDays,
    required this.mastered,
    required this.inProgress,
    required this.total,
    required this.recommendedUnit,
    this.activeTask,
    required this.weakPatterns,
    this.lastSession,
  });

  factory HomeSnapshot.fromJson(Map<String, dynamic> json) {
    final learner = json['learner'] as Map<String, dynamic>;
    final progress = json['progress'] as Map<String, dynamic>;
    final rawTask = json['activeTask'] as Map<String, dynamic>?;
    final rawLast = json['lastSession'] as Map<String, dynamic>?;
    return HomeSnapshot(
      level: learner['level'] as String,
      streakDays: learner['streakDays'] as int,
      mastered: progress['mastered'] as int,
      inProgress: progress['inProgress'] as int,
      total: progress['total'] as int,
      recommendedUnit: CurriculumUnit.fromJson(json['recommendedUnit'] as Map<String, dynamic>),
      activeTask: rawTask != null ? TutorTask.fromJson(rawTask) : null,
      weakPatterns: [
        for (final item in json['weakPatterns'] as List<dynamic>)
          ErrorPattern.fromJson(item as Map<String, dynamic>),
      ],
      lastSession: rawLast != null ? StudySessionSummary.fromJson(rawLast) : null,
    );
  }

  final String level;
  final int streakDays;
  final int mastered;
  final int inProgress;
  final int total;
  final CurriculumUnit recommendedUnit;
  final TutorTask? activeTask;
  final List<ErrorPattern> weakPatterns;
  final StudySessionSummary? lastSession;
}

class LivePhaseState {
  const LivePhaseState({
    required this.phase,
    required this.difficulty,
    required this.unitId,
    required this.unitTitle,
    required this.cefrBand,
    required this.structures,
    this.drillIndex,
    this.drillTotal,
    this.drillPrompt,
    this.drillStatus,
    this.mission,
    this.stretchHint,
    this.stretchConnectors = const [],
    this.microDrillTip,
    this.scene,
  });

  factory LivePhaseState.fromJson(Map<String, dynamic> json) {
    final rawTip = json['microDrillTip'] as Map<String, dynamic>?;
    final rawScene = json['scene'] as Map<String, dynamic>?;
    return LivePhaseState(
      phase: json['phase'] as String,
      difficulty: (json['difficulty'] as String?) ?? 'base',
      unitId: json['unitId'] as String,
      unitTitle: json['unitTitle'] as String,
      cefrBand: json['cefrBand'] as String,
      structures: [
        for (final item in (json['structures'] as List<dynamic>? ?? const []))
          GrammarStructure.fromJson(item as Map<String, dynamic>),
      ],
      drillIndex: json['drillIndex'] as int?,
      drillTotal: json['drillTotal'] as int?,
      drillPrompt: json['drillPrompt'] as String?,
      drillStatus: json['drillStatus'] as String?,
      mission: json['mission'] as String?,
      stretchHint: json['stretchHint'] as String?,
      stretchConnectors: [
        for (final item in (json['stretchConnectors'] as List<dynamic>? ?? const [])) item as String,
      ],
      microDrillTip: rawTip != null
          ? StructureNote(
              issue: rawTip['issue'] as String,
              fix: rawTip['fix'] as String,
              why: rawTip['why'] as String,
            )
          : null,
      scene: rawScene != null ? DailyScene.fromJson(rawScene) : null,
    );
  }

  final String phase;
  final String difficulty;
  final String unitId;
  final String unitTitle;
  final String cefrBand;
  final List<GrammarStructure> structures;
  final int? drillIndex;
  final int? drillTotal;
  final String? drillPrompt;
  final String? drillStatus;
  final String? mission;
  final String? stretchHint;
  final List<String> stretchConnectors;
  final StructureNote? microDrillTip;
  final DailyScene? scene;

  bool get isStretched => difficulty == 'stretched';
}

class TurnHintItem {
  const TurnHintItem({required this.kind, required this.text});

  factory TurnHintItem.fromJson(Map<String, dynamic> json) => TurnHintItem(
        kind: json['kind'] as String,
        text: json['text'] as String,
      );

  final String kind;
  final String text;

  bool get isFull => kind == 'full';
  bool get isStarter => kind == 'starter';
}

class TurnHints {
  const TurnHints({
    required this.turnId,
    required this.difficulty,
    required this.hints,
  });

  factory TurnHints.fromJson(Map<String, dynamic> json) => TurnHints(
        turnId: json['turnId'] as int,
        difficulty: (json['difficulty'] as String?) ?? 'base',
        hints: [
          for (final item in (json['hints'] as List<dynamic>? ?? const []))
            TurnHintItem.fromJson(item as Map<String, dynamic>),
        ],
      );

  final int turnId;
  final String difficulty;
  final List<TurnHintItem> hints;

  bool get isStretched => difficulty == 'stretched';
}

class SessionRecap {
  const SessionRecap({
    required this.sessionId,
    required this.unitId,
    required this.unitTitle,
    required this.summary,
    required this.wins,
    required this.focusNext,
    required this.unitStatus,
    required this.drillsCompleted,
    required this.turnsCount,
    required this.naturalTurns,
    required this.reachedStretch,
    this.nextTaskTitle,
    this.nextTaskDescription,
    this.scene,
  });

  factory SessionRecap.fromJson(Map<String, dynamic> json) {
    final rawTask = json['nextTask'] as Map<String, dynamic>?;
    final rawScene = json['scene'] as Map<String, dynamic>?;
    return SessionRecap(
      sessionId: json['sessionId'] as String,
      unitId: json['unitId'] as String,
      unitTitle: json['unitTitle'] as String,
      summary: json['summary'] as String,
      wins: [for (final item in json['wins'] as List<dynamic>) item as String],
      focusNext: [for (final item in json['focusNext'] as List<dynamic>) item as String],
      unitStatus: json['unitStatus'] as String,
      drillsCompleted: json['drillsCompleted'] as int,
      turnsCount: json['turnsCount'] as int,
      naturalTurns: json['naturalTurns'] as int,
      reachedStretch: json['reachedStretch'] as bool,
      nextTaskTitle: rawTask?['title'] as String?,
      nextTaskDescription: rawTask?['description'] as String?,
      scene: rawScene != null ? DailyScene.fromJson(rawScene) : null,
    );
  }

  final String sessionId;
  final String unitId;
  final String unitTitle;
  final String summary;
  final List<String> wins;
  final List<String> focusNext;
  final String unitStatus;
  final int drillsCompleted;
  final int turnsCount;
  final int naturalTurns;
  final bool reachedStretch;
  final String? nextTaskTitle;
  final String? nextTaskDescription;
  final DailyScene? scene;
}
