import 'device.dart';

/// Where there is no browser: tests, and what a native app will replace.
Device thisDevice({bool paths = false}) => MemoryDevice();
