import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

const int keysymBackspace = 0xff08;
const int keysymTab = 0xff09;
const int keysymEnter = 0xff0d;
const int keysymEscape = 0xff1b;
const int keysymControl = 0xffe3;
const int keysymAlt = 0xffe9;
const int keysymDelete = 0xffff;

final Map<LogicalKeyboardKey, int> _special = <LogicalKeyboardKey, int>{
  LogicalKeyboardKey.backspace: keysymBackspace,
  LogicalKeyboardKey.tab: keysymTab,
  LogicalKeyboardKey.enter: keysymEnter,
  LogicalKeyboardKey.numpadEnter: keysymEnter,
  LogicalKeyboardKey.escape: keysymEscape,
  LogicalKeyboardKey.insert: 0xff63,
  LogicalKeyboardKey.delete: keysymDelete,
  LogicalKeyboardKey.home: 0xff50,
  LogicalKeyboardKey.end: 0xff57,
  LogicalKeyboardKey.pageUp: 0xff55,
  LogicalKeyboardKey.pageDown: 0xff56,
  LogicalKeyboardKey.arrowLeft: 0xff51,
  LogicalKeyboardKey.arrowUp: 0xff52,
  LogicalKeyboardKey.arrowRight: 0xff53,
  LogicalKeyboardKey.arrowDown: 0xff54,
  LogicalKeyboardKey.shiftLeft: 0xffe1,
  LogicalKeyboardKey.shiftRight: 0xffe2,
  LogicalKeyboardKey.controlLeft: keysymControl,
  LogicalKeyboardKey.controlRight: 0xffe4,
  LogicalKeyboardKey.altLeft: keysymAlt,
  LogicalKeyboardKey.altRight: 0xffea,
  LogicalKeyboardKey.metaLeft: 0xffe7,
  LogicalKeyboardKey.metaRight: 0xffe8,
  LogicalKeyboardKey.f1: 0xffbe,
  LogicalKeyboardKey.f2: 0xffbf,
  LogicalKeyboardKey.f3: 0xffc0,
  LogicalKeyboardKey.f4: 0xffc1,
  LogicalKeyboardKey.f5: 0xffc2,
  LogicalKeyboardKey.f6: 0xffc3,
  LogicalKeyboardKey.f7: 0xffc4,
  LogicalKeyboardKey.f8: 0xffc5,
  LogicalKeyboardKey.f9: 0xffc6,
  LogicalKeyboardKey.f10: 0xffc7,
  LogicalKeyboardKey.f11: 0xffc8,
  LogicalKeyboardKey.f12: 0xffc9,
};

/// X11 keysym of a Unicode character.
int keysymForRune(int rune) => rune <= 0xff ? rune : 0x01000000 | rune;

/// X11 keysym of a pressed key, or null when it has none.
int? keysymForKey(LogicalKeyboardKey key, String? character) {
  final special = _special[key];
  if (special != null) return special;
  if (character != null && character.isNotEmpty) {
    final rune = character.runes.first;
    // Ctrl+C arrives as a control character; the remote side wants the letter.
    if (rune >= 0x20 && rune != 0x7f) return keysymForRune(rune);
  }
  return key.keyId >= 0x20 && key.keyId <= 0xff ? key.keyId : null;
}

/// RFB button mask (1 left, 2 middle, 4 right) for Flutter's button bits.
int rfbButtonMask(int buttons) =>
    (buttons & kPrimaryButton != 0 ? 1 : 0) |
    (buttons & kMiddleMouseButton != 0 ? 2 : 0) |
    (buttons & kSecondaryButton != 0 ? 4 : 0);
