import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/favourites.dart';

/// Pins an app to Home, or takes it off.
class FavouriteButton extends ConsumerWidget {
  const FavouriteButton(this.uuid, {super.key});
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(favouritesProvider.select((f) => f.contains(uuid)));
    return AppIconButton(
      on ? LucideIcons.starOff : LucideIcons.star,
      label: on ? 'Take off Home' : 'Add to Home',
      onPressed: () {
        HapticFeedback.selectionClick();
        ref.read(favouritesProvider.notifier).toggle(uuid);
        toast(context, on ? 'No longer on Home' : 'Now on Home, under Favourites');
      },
    );
  }
}
