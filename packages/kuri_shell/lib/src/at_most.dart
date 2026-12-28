import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

/// Lets a field have as many characters as a service takes, counted as
/// services do: by Unicode code points. A field's own `maxLength` counts an
/// emoji of several as one, so that what it lets in may be refused.
class AtMost extends TextInputFormatter {
  AtMost(this.most);

  final int most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.runes.length <= most) return newValue;
    // What is being composed is cut once it is done.
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    // Typed into a full one, nothing at its end is pushed out.
    if (oldValue.text.runes.length == most && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final kept = StringBuffer();
    var left = most;
    // Nothing is cut in two.
    for (final one in newValue.text.characters) {
      left -= one.runes.length;
      if (left < 0) break;
      kept.write(one);
    }
    final text = kept.toString();
    int within(int at) => at.clamp(-1, text.length);
    return TextEditingValue(
      text: text,
      selection: newValue.selection.copyWith(
        baseOffset: within(newValue.selection.baseOffset),
        extentOffset: within(newValue.selection.extentOffset),
      ),
    );
  }
}
