import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The app's own native code: MainActivity.kt on Android and AppDelegate.swift on iPhone.
const phoneChannel = MethodChannel('dev.deckhand/phone');

/// False in tests and on a computer, where there is no native code to answer.
bool get hasPhoneChannel => debugHasPhoneChannel ?? (Platform.isAndroid || Platform.isIOS);

@visibleForTesting
bool? debugHasPhoneChannel;
