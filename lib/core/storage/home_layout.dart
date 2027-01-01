import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prefs.dart';

/// What Home can show below the overview, which always stays: it says when something is wrong.
enum HomePart {
  apps('Apps', 'Your favourites'),
  servers('Servers', 'And how busy they are'),
  projects('Projects', 'The first few projects'),
  recent('Recent deployments', 'And how they went');

  const HomePart(this.label, this.help);
  final String label, help;
}

@immutable
class HomeLayout {
  const HomeLayout({this.order = HomePart.values, this.hidden = const {}});
  final List<HomePart> order;
  final Set<HomePart> hidden;

  List<HomePart> get shown => [
    for (final p in order)
      if (!hidden.contains(p)) p,
  ];

  HomeLayout toggle(HomePart part) =>
      HomeLayout(order: order, hidden: hidden.contains(part) ? hidden.difference({part}) : {...hidden, part});

  HomeLayout move(HomePart part, int by) {
    final next = [...order], at = next.indexOf(part), to = at + by;
    if (to < 0 || to >= next.length) return this;
    next
      ..removeAt(at)
      ..insert(to, part);
    return HomeLayout(order: next, hidden: hidden);
  }

  @override
  bool operator ==(Object other) =>
      other is HomeLayout && listEquals(other.order, order) && setEquals(other.hidden, hidden);
  @override
  int get hashCode => Object.hash(Object.hashAll(order), Object.hashAllUnordered(hidden));
}

final homeLayoutProvider = NotifierProvider<HomeLayoutController, HomeLayout>(HomeLayoutController.new);

class HomeLayoutController extends Notifier<HomeLayout> {
  static const _order = 'home.order', _hidden = 'home.hidden';

  @override
  HomeLayout build() {
    final p = ref.watch(prefsProvider), names = HomePart.values.asNameMap();
    final saved = [for (final n in p.getStringList(_order) ?? const <String>[]) ?names[n]];
    return HomeLayout(
      // A part that is newer than what was saved comes last.
      order: {...saved, ...HomePart.values}.toList(),
      hidden: {for (final n in p.getStringList(_hidden) ?? const <String>[]) ?names[n]},
    );
  }

  void set(HomeLayout next) {
    state = next;
    ref.read(prefsProvider)
      ..setStringList(_order, [for (final p in next.order) p.name])
      ..setStringList(_hidden, [for (final p in next.hidden) p.name]);
  }
}
