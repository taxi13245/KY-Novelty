import 'package:flutter/foundation.dart';

/// One synopsis substring and the minimum number of occurrences to exclude it.
@immutable
class SynopsisStringExclusionRule {
  /// Creates a synopsis exclusion rule.
  const SynopsisStringExclusionRule({
    required this.text,
    required this.minimumCount,
  });

  /// Creates a rule from stored JSON.
  factory SynopsisStringExclusionRule.fromJson(Map<String, dynamic> json) {
    final text = json['text'];
    final minimumCount = json['minimumCount'];
    if (text is! String || text.trim().isEmpty) {
      throw const FormatException('あらすじ文字列設定の形式が正しくありません');
    }
    if (minimumCount is! int || minimumCount < 1) {
      throw const FormatException('あらすじ文字列の回数は1以上である必要があります');
    }
    return SynopsisStringExclusionRule(
      text: text,
      minimumCount: minimumCount,
    );
  }

  /// Literal substring counted in a synopsis.
  final String text;

  /// Minimum number of non-overlapping occurrences required for exclusion.
  final int minimumCount;

  /// Converts this rule to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'text': text,
    'minimumCount': minimumCount,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SynopsisStringExclusionRule &&
          text == other.text &&
          minimumCount == other.minimumCount;

  @override
  int get hashCode => Object.hash(text, minimumCount);
}

/// Persistent exclusion rules for Kakuyomu ranking results.
@immutable
class KakuyomuNovelExclusionSettings {
  /// Creates exclusion settings.
  KakuyomuNovelExclusionSettings({
    this.isSynopsisCharacterEnabled = false,
    List<SynopsisStringExclusionRule> synopsisRules =
        const <SynopsisStringExclusionRule>[],
    this.areTagsEnabled = false,
    List<String> excludedTags = const <String>[],
    this.isMaximumEpisodeCountEnabled = false,
    this.maximumEpisodeCount = 1,
  }) : synopsisRules = List<SynopsisStringExclusionRule>.unmodifiable(
         synopsisRules,
       ),
       excludedTags = List<String>.unmodifiable(excludedTags);

  /// Creates settings from a JSON-compatible map.
  factory KakuyomuNovelExclusionSettings.fromJson(
    Map<String, dynamic> json,
  ) {
    final minimumSynopsisCharacterCount =
        json['minimumSynopsisCharacterCount'] as int? ?? 1;
    final excludedTags = json['excludedTags'];
    if (excludedTags != null &&
        (excludedTags is! List || excludedTags.any((tag) => tag is! String))) {
      throw const FormatException('除外タグ設定の形式が正しくありません');
    }

    final synopsisRules = json['synopsisRules'];
    if (synopsisRules != null &&
        (synopsisRules is! List ||
            synopsisRules.any(
              (rule) => rule is! Map<String, dynamic>,
            ))) {
      throw const FormatException('あらすじ文字列設定の形式が正しくありません');
    }

    final settings = KakuyomuNovelExclusionSettings(
      isSynopsisCharacterEnabled:
          json['isSynopsisCharacterEnabled'] as bool? ?? false,
      synopsisRules: synopsisRules == null
          ? _legacySynopsisRules(json, minimumSynopsisCharacterCount)
          : (synopsisRules as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .map(SynopsisStringExclusionRule.fromJson)
                .toList(),
      areTagsEnabled: json['areTagsEnabled'] as bool? ?? false,
      excludedTags: (excludedTags as List<dynamic>? ?? const <dynamic>[])
          .cast<String>(),
      isMaximumEpisodeCountEnabled:
          json['isMaximumEpisodeCountEnabled'] as bool? ?? false,
      maximumEpisodeCount: json['maximumEpisodeCount'] as int? ?? 1,
    );
    if (minimumSynopsisCharacterCount < 1 ||
        settings.synopsisRules.any((rule) => rule.minimumCount < 1) ||
        settings.maximumEpisodeCount < 1) {
      throw const FormatException('除外設定の数値は1以上である必要があります');
    }
    return settings;
  }

  static List<SynopsisStringExclusionRule> _legacySynopsisRules(
    Map<String, dynamic> json,
    int minimumCount,
  ) {
    final legacyStrings = json['synopsisStrings'];
    if (legacyStrings != null) {
      if (legacyStrings is! List ||
          legacyStrings.any((text) => text is! String)) {
        throw const FormatException('あらすじ文字列設定の形式が正しくありません');
      }
      return legacyStrings
          .cast<String>()
          .where((text) => text.trim().isNotEmpty)
          .map(
            (text) => SynopsisStringExclusionRule(
              text: text,
              minimumCount: minimumCount,
            ),
          )
          .toList();
    }

    final legacyString = json['synopsisCharacter'];
    if (legacyString == null) return const <SynopsisStringExclusionRule>[];
    if (legacyString is! String) {
      throw const FormatException('あらすじ文字列設定の形式が正しくありません');
    }
    return legacyString.trim().isEmpty
        ? const <SynopsisStringExclusionRule>[]
        : <SynopsisStringExclusionRule>[
            SynopsisStringExclusionRule(
              text: legacyString,
              minimumCount: minimumCount,
            ),
          ];
  }

  /// Whether to exclude works whose synopsis contains the target often enough.
  final bool isSynopsisCharacterEnabled;

  /// Literal strings counted independently with per-string thresholds.
  final List<SynopsisStringExclusionRule> synopsisRules;

  /// Whether to exclude works matching any configured tag.
  final bool areTagsEnabled;

  /// Tags matched as case-sensitive substrings of the work's tags.
  final List<String> excludedTags;

  /// Whether to exclude works at or below [maximumEpisodeCount].
  final bool isMaximumEpisodeCountEnabled;

  /// Maximum public episode count to exclude.
  final int maximumEpisodeCount;

  /// Returns a copy with selected values replaced.
  KakuyomuNovelExclusionSettings copyWith({
    bool? isSynopsisCharacterEnabled,
    List<SynopsisStringExclusionRule>? synopsisRules,
    bool? areTagsEnabled,
    List<String>? excludedTags,
    bool? isMaximumEpisodeCountEnabled,
    int? maximumEpisodeCount,
  }) {
    return KakuyomuNovelExclusionSettings(
      isSynopsisCharacterEnabled:
          isSynopsisCharacterEnabled ?? this.isSynopsisCharacterEnabled,
      synopsisRules: synopsisRules ?? this.synopsisRules,
      areTagsEnabled: areTagsEnabled ?? this.areTagsEnabled,
      excludedTags: excludedTags ?? this.excludedTags,
      isMaximumEpisodeCountEnabled:
          isMaximumEpisodeCountEnabled ?? this.isMaximumEpisodeCountEnabled,
      maximumEpisodeCount: maximumEpisodeCount ?? this.maximumEpisodeCount,
    );
  }

  /// Converts these settings to a JSON-compatible map.
  Map<String, Object?> toJson() => <String, Object?>{
    'isSynopsisCharacterEnabled': isSynopsisCharacterEnabled,
    'synopsisRules': synopsisRules.map((rule) => rule.toJson()).toList(),
    'areTagsEnabled': areTagsEnabled,
    'excludedTags': excludedTags,
    'isMaximumEpisodeCountEnabled': isMaximumEpisodeCountEnabled,
    'maximumEpisodeCount': maximumEpisodeCount,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KakuyomuNovelExclusionSettings &&
          isSynopsisCharacterEnabled == other.isSynopsisCharacterEnabled &&
          listEquals(synopsisRules, other.synopsisRules) &&
          areTagsEnabled == other.areTagsEnabled &&
          listEquals(excludedTags, other.excludedTags) &&
          isMaximumEpisodeCountEnabled == other.isMaximumEpisodeCountEnabled &&
          maximumEpisodeCount == other.maximumEpisodeCount;

  @override
  int get hashCode => Object.hash(
    isSynopsisCharacterEnabled,
    Object.hashAll(synopsisRules),
    areTagsEnabled,
    Object.hashAll(excludedTags),
    isMaximumEpisodeCountEnabled,
    maximumEpisodeCount,
  );
}
