import 'dart:convert';

import '../core/chart_spec.dart';
import 'text.dart';

/// What a phrase in a question asks for.
sealed class Meaning {
  const Meaning();
}

class Ignore extends Meaning {
  const Ignore();
}

class AggWord extends Meaning {
  const AggWord(this.agg);
  final Agg agg;
}

class RankWord extends Meaning {
  const RankWord({required this.ascending});
  final bool ascending;
}

class KindWord extends Meaning {
  const KindWord(this.kind);
  final ChartKind kind;
}

class PeriodWord extends Meaning {
  const PeriodWord(this.period);
  final Period period;
}

class GrainWord extends Meaning {
  const GrainWord(this.grain);
  final TimeGrain grain;
}

/// The words the interpreter knows, read from `assets/lang/words.json` so that
/// phrases can be added without writing code.
class Lexicon {
  Lexicon._(this.phrases, this.concepts);

  factory Lexicon.parse(String source) {
    final json = jsonDecode(source) as Map<String, Object?>;
    final phrases = <String, Meaning>{};
    void add(Object? words, Meaning meaning) {
      for (final word in (words as List).cast<String>()) {
        phrases[tokenise(word).join(' ')] = meaning;
      }
    }

    // Later groups win, so a word can be taken out of the ignore list.
    add(json['ignore'], const Ignore());
    final agg = json['agg'] as Map<String, Object?>;
    for (final a in Agg.values) {
      add(agg[a.name], AggWord(a));
    }
    final rank = json['rank'] as Map<String, Object?>;
    add(rank['top'], const RankWord(ascending: false));
    add(rank['bottom'], const RankWord(ascending: true));
    final kind = json['kind'] as Map<String, Object?>;
    for (final e in kind.entries) {
      add(e.value, KindWord(ChartKind.values.byName(e.key)));
    }
    final period = json['period'] as Map<String, Object?>;
    for (final p in Period.values) {
      add(period[p.name], PeriodWord(p));
    }
    final grain = json['grain'] as Map<String, Object?>;
    for (final g in TimeGrain.values) {
      add(grain[g.name], GrainWord(g));
    }
    return Lexicon._(phrases, [
      for (final group in (json['concepts'] as List).cast<List<Object?>>())
        {for (final w in group.cast<String>()) tokenise(w).join(' ')},
    ]);
  }

  final Map<String, Meaning> phrases;

  /// Groups of words that name the same kind of column.
  final List<Set<String>> concepts;
}
