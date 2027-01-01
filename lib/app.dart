import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme/theme_controller.dart';
import 'features/connect/lock_screen.dart';

class DeckhandApp extends ConsumerStatefulWidget {
  const DeckhandApp({super.key});
  @override
  ConsumerState<DeckhandApp> createState() => _DeckhandAppState();
}

class _DeckhandAppState extends ConsumerState<DeckhandApp> {
  @override
  void initState() {
    super.initState();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(['Geist fonts'], await rootBundle.loadString('assets/fonts/OFL.txt'));
      yield LicenseEntryWithLineBreaks(['Inter, IBM Plex, Figtree, Atkinson Hyperlegible and JetBrains Mono fonts'], await rootBundle.loadString('assets/fonts/OFL-more.txt'));
      yield LicenseEntryWithLineBreaks(['Devicon logos'], await rootBundle.loadString('assets/tech/LICENSE'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = ref.watch(themeProvider);
    return MaterialApp.router(
      title: 'Deckhand',
      debugShowCheckedModeBanner: false,
      theme: theme.theme(Brightness.light),
      darkTheme: theme.theme(Brightness.dark),
      themeMode: theme.mode,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => MediaQuery(data: theme.media(MediaQuery.of(context)), child: LockGate(child: child!)),
    );
  }
}
