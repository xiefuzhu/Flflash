// 契约版本 v1

/// Hour of local day at which a new logical learning day begins (04:00).
const int kLogicalDayRolloverHour = 4;

/// Required "remembered" count on a learning day to graduate a card.
const int kDailyLearningReps = 4;

/// Review interval ladder (days) after graduating (`streak = 1` -> 1 day,
/// `streak = 2` -> 3 days, ..., capped at 30 days).
const List<int> kRememberIntervals = <int>[1, 3, 7, 14, 30];

/// Maximum distinct cards drawn into a single review session batch.
const int kMaxSessionBatchSize = 20;

/// Default daily newly-introduced cards per deck.
const int kDefaultDailyNewCardsPerDeck = 20;

/// Minimum configurable daily new card limit per deck.
const int kMinDailyNewCardsPerDeck = 0;

/// Maximum configurable daily new card limit per deck.
const int kMaxDailyNewCardsPerDeck = 100;

/// Reinsertion offset in the remaining queue when a card stays in learning.
const int kLearningReinsertGap = 3;

/// Post-reveal keyboard input guard duration in milliseconds.
const int kRevealProtectionMs = 180;

/// Maximum cards sampled for a single AI quiz generation request.
const int kMaxAiQuizSampleCards = 40;

/// Maximum character length per card side sent to AI quiz endpoint.
const int kMaxAiCardFieldChars = 500;

/// Default OpenAI-compatible API base URL.
const String kDefaultAiBaseUrl = 'https://api.openai.com/v1';

/// Standard 6-column CSV header order for cross-device exchange.
const List<String> kStandardCsvHeaders = <String>[
  'card_id',
  'deck_id',
  'deck',
  'front',
  'back',
  'tags',
];
