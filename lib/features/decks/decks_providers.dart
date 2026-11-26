import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/contracts/app_providers.dart';
import '../../core/models/models.dart';

/// Immutable query key for watching filtered cards inside a deck.
@immutable
class DeckCardsFilter {
  const DeckCardsFilter({
    required this.deckId,
    this.searchQuery = '',
    this.tagFilter,
  });

  final String deckId;
  final String searchQuery;
  final String? tagFilter;

  DeckCardsFilter copyWith({
    String? deckId,
    String? searchQuery,
    String? tagFilter,
    bool clearTagFilter = false,
  }) {
    return DeckCardsFilter(
      deckId: deckId ?? this.deckId,
      searchQuery: searchQuery ?? this.searchQuery,
      tagFilter: clearTagFilter ? null : (tagFilter ?? this.tagFilter),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DeckCardsFilter &&
            other.deckId == deckId &&
            other.searchQuery == searchQuery &&
            other.tagFilter == tagFilter;
  }

  @override
  int get hashCode => Object.hash(deckId, searchQuery, tagFilter);
}

/// Reactive stream of all deck summaries ordered by `sortOrder` and `createdAtMs`.
final deckSummariesProvider = StreamProvider.autoDispose<List<DeckSummary>>((
  ref,
) {
  final repository = ref.watch(deckRepositoryProvider);
  final clock = ref.watch(clockProvider);
  return repository.watchDeckSummaries(now: clock.now());
});

/// Reactive lookup of a single [DeckSummary] by `deckId`.
final deckSummaryByIdProvider =
    Provider.autoDispose.family<AsyncValue<DeckSummary?>, String>((
      ref,
      deckId,
    ) {
      final summariesAsync = ref.watch(deckSummariesProvider);
      return summariesAsync.whenData((summaries) {
        for (final deck in summaries) {
          if (deck.id == deckId) {
            return deck;
          }
        }
        return null;
      });
    });

/// Unfiltered reactive stream of all cards inside a given `deckId`.
final allCardsInDeckProvider =
    StreamProvider.autoDispose.family<List<Flashcard>, String>((ref, deckId) {
      final repository = ref.watch(deckRepositoryProvider);
      return repository.watchCardsInDeck(deckId);
    });

/// Filtered reactive stream of cards matching [DeckCardsFilter].
final filteredDeckCardsProvider =
    StreamProvider.autoDispose.family<List<Flashcard>, DeckCardsFilter>((
      ref,
      filter,
    ) {
      final repository = ref.watch(deckRepositoryProvider);
      return repository.watchCardsInDeck(
        filter.deckId,
        searchQuery: filter.searchQuery,
        tagFilter: filter.tagFilter,
      );
    });

/// Sorted unique list of tags currently used in `deckId`, updated reactively
/// whenever cards in the deck are added, edited, moved, or deleted.
final deckTagsProvider =
    Provider.autoDispose.family<AsyncValue<List<String>>, String>((
      ref,
      deckId,
    ) {
      final allCardsAsync = ref.watch(allCardsInDeckProvider(deckId));
      return allCardsAsync.whenData((cards) {
        final uniqueTags = <String>{};
        for (final card in cards) {
          uniqueTags.addAll(card.tags);
        }
        final sorted = uniqueTags.toList(growable: false)..sort();
        return List<String>.unmodifiable(sorted);
      });
    });

/// Immutable UI query and multi-selection state for a deck detail view.
@immutable
class DeckDetailUiState {
  const DeckDetailUiState({
    this.searchQuery = '',
    this.selectedTag,
    this.isSelectionMode = false,
    this.selectedCardIds = const <String>{},
  });

  final String searchQuery;
  final String? selectedTag;
  final bool isSelectionMode;
  final Set<String> selectedCardIds;

  DeckDetailUiState copyWith({
    String? searchQuery,
    String? selectedTag,
    bool clearSelectedTag = false,
    bool? isSelectionMode,
    Set<String>? selectedCardIds,
  }) {
    return DeckDetailUiState(
      searchQuery: searchQuery ?? this.searchQuery,
      selectedTag: clearSelectedTag ? null : (selectedTag ?? this.selectedTag),
      isSelectionMode: isSelectionMode ?? this.isSelectionMode,
      selectedCardIds: selectedCardIds != null
          ? Set<String>.unmodifiable(selectedCardIds)
          : this.selectedCardIds,
    );
  }
}

/// Manages search query, tag chip filter, and multi-select card IDs per deck.
class DeckDetailUiController extends Notifier<DeckDetailUiState> {
  DeckDetailUiController(this.deckId);

  final String deckId;

  @override
  DeckDetailUiState build() => const DeckDetailUiState();

  void setSearchQuery(String query) {
    if (state.searchQuery == query) {
      return;
    }
    state = state.copyWith(searchQuery: query);
  }

  void setSelectedTag(String? tag) {
    final normalized = (tag == null || tag.isEmpty) ? null : tag;
    if (state.selectedTag == normalized) {
      return;
    }
    if (normalized == null) {
      state = state.copyWith(clearSelectedTag: true);
    } else {
      state = state.copyWith(selectedTag: normalized);
    }
  }

  void enterSelectionMode({String? initialCardId}) {
    final nextIds = <String>{...state.selectedCardIds};
    if (initialCardId != null && initialCardId.isNotEmpty) {
      nextIds.add(initialCardId);
    }
    state = state.copyWith(
      isSelectionMode: true,
      selectedCardIds: nextIds,
    );
  }

  void exitSelectionMode() {
    if (!state.isSelectionMode && state.selectedCardIds.isEmpty) {
      return;
    }
    state = state.copyWith(
      isSelectionMode: false,
      selectedCardIds: const <String>{},
    );
  }

  void toggleSelectionMode() {
    if (state.isSelectionMode) {
      exitSelectionMode();
    } else {
      enterSelectionMode();
    }
  }

  void toggleCardSelection(String cardId) {
    final nextIds = <String>{...state.selectedCardIds};
    if (!nextIds.remove(cardId)) {
      nextIds.add(cardId);
    }
    state = state.copyWith(
      isSelectionMode: true,
      selectedCardIds: nextIds,
    );
  }

  void selectAllVisible(Iterable<String> visibleCardIds) {
    final visibleSet = visibleCardIds.toSet();
    final allVisibleSelected =
        visibleSet.isNotEmpty && visibleSet.every(state.selectedCardIds.contains);
    if (allVisibleSelected) {
      final remaining = <String>{...state.selectedCardIds}
        ..removeAll(visibleSet);
      state = state.copyWith(
        isSelectionMode: true,
        selectedCardIds: remaining,
      );
    } else {
      state = state.copyWith(
        isSelectionMode: true,
        selectedCardIds: <String>{...state.selectedCardIds, ...visibleSet},
      );
    }
  }

  void pruneMissingCards(Set<String> validCardIds) {
    if (state.selectedCardIds.isEmpty) {
      return;
    }
    final filtered = state.selectedCardIds.intersection(validCardIds);
    if (filtered.length != state.selectedCardIds.length) {
      state = state.copyWith(selectedCardIds: filtered);
    }
  }
}

/// Family provider for [DeckDetailUiController] scoped to a `deckId`.
final deckDetailUiProvider = NotifierProvider.autoDispose
    .family<DeckDetailUiController, DeckDetailUiState, String>(
      DeckDetailUiController.new,
    );
