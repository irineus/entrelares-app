/// U-27 — the components the reader ACTS through: the field, the choice, the
/// pair of buttons that ends a form, and the avatar that says whose row this is.
library;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'fit.dart';
import 'sheets.dart';

/// A text field with a label that is always visible.
///
/// That is the accessibility decision of this item, not a style preference: the
/// field border is a light hairline (`#E5E7EB` measures ≈1.2:1 against the card
/// it sits on, where WCAG 1.4.11 asks 3:1), and the norm's other accepted
/// closure is a persistent visible label. A bare placeholder that disappears the
/// moment someone types would leave the field with no accessible name at all.
class AppTextField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final String? hint;
  final String? helper;

  /// A helper here is a sentence, not a word — `register`'s family-name hint is
  /// three lines long — so the default is generous instead of Material's one.
  final int helperMaxLines;
  final String? errorText;
  final bool obscureText;
  final bool enabled;
  final int? maxLines;

  /// With [maxLines], the field grows from this many lines to that many as
  /// the text wraps; null keeps it [maxLines] tall from the start.
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final Widget? suffixIcon;
  final bool autofocus;
  final bool readOnly;

  /// Passed straight through: the browser and the OS keychain fill these, and
  /// the invite flow's e-mail field is `readOnly` precisely because the
  /// database trigger refuses any address but the invited one.
  final List<String>? autofillHints;
  final TextCapitalization textCapitalization;

  /// A counter under the field is noise when the limit exists to protect the
  /// column, not to pace the writer — the app hides it everywhere it caps a
  /// name, so hiding is the default here.
  final bool showCounter;

  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.hint,
    this.helper,
    this.helperMaxLines = 3,
    this.errorText,
    this.obscureText = false,
    this.enabled = true,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.suffixIcon,
    this.autofocus = false,
    this.readOnly = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.showCounter = false,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      initialValue: initialValue,
      obscureText: obscureText,
      enabled: enabled,
      maxLines: obscureText ? 1 : maxLines,
      minLines: obscureText ? null : minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      validator: validator,
      autofocus: autofocus,
      readOnly: readOnly,
      autofillHints: autofillHints,
      textCapitalization: textCapitalization,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: helperMaxLines,
        errorText: errorText,
        // U-64: a field error is a sentence ("A senha precisa ter pelo menos 8
        // caracteres.") — one line cut it at "caracter…" on a 360 dp phone.
        errorMaxLines: 3,
        suffixIcon: suffixIcon,
        counterText: showCounter || maxLength == null ? null : '',
      ),
    );
  }
}

/// One choice among a few, as a segmented control — the app's default for a
/// filter with two to four options.
///
/// It deliberately does NOT decide to become a dropdown past some count: how
/// many options still fit is a screen's judgement, and silently changing a
/// four-tab filter into a menu would change how people navigate it.
class AppSegmented<T> extends StatelessWidget {
  final List<({T value, String label})> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Read out instead of the segments when the control's purpose is not
  /// obvious from the labels alone (the PDF period picker leans on this).
  final String? semantics;

  /// A filter that is mid-load takes no new choice — the audit tab would
  /// otherwise fire a second read over the first.
  final bool enabled;

  const AppSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.semantics,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final button = SegmentedButton<T>(
      segments: [
        for (final o in options)
          ButtonSegment(
            value: o.value,
            // U-64 (T-103 audit): four segments at 360 dp broke "Recentes"
            // into "Recente / s" at the DEFAULT scale. A label is one line:
            // it shrinks to the U-48 floor and, past it, ellipsizes — never
            // a word cut across two lines.
            label: AppShrinkToFit(
              alignment: Alignment.center,
              child: Text(
                o.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
      // The default 12 dp each side spent a whole label's width on air across
      // four segments; 8 keeps the pill's shape and gives it back.
      style: const ButtonStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      ),
      selected: {selected},
      // The check mark eats the label's room on a phone, and the fill already
      // says which one is chosen.
      showSelectedIcon: false,
      onSelectionChanged: enabled ? (s) => onChanged(s.first) : null,
    );
    return semantics == null
        ? button
        : Semantics(label: semantics, child: button);
  }
}

/// The pair of buttons that ends a form or a confirmation, in THIS app's order:
/// the confirming action FIRST, the way out after it.
///
/// That is not Material's default order, and it is deliberate — it is the order
/// the Blazor app has used since it shipped (`bulk-delete-actions`, every
/// `AlertDialog` here), and the people who meet the Flutter app at the cutover
/// arrive with that muscle memory. Parity is the floor; a silently mirrored
/// confirmation is exactly the kind of change that costs a wrong tap.
///
/// [busy] disables both and puts a spinner in the primary — a form mid-save
/// must not offer a cancel that races the write it cannot recall.
class AppActionPair extends StatelessWidget {
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool busy;

  /// A destructive primary (delete, leave, revoke) takes the danger tone.
  final bool destructive;

  const AppActionPair({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.busy = false,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final primary = FilledButton(
      onPressed: busy ? null : onPrimary,
      style: destructive
          ? FilledButton.styleFrom(
              backgroundColor: tokens.danger.solid,
              foregroundColor: tokens.danger.onSolid)
          : null,
      child: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2))
          : Text(primaryLabel),
    );
    if (secondaryLabel == null) {
      return SizedBox(width: double.infinity, child: primary);
    }
    return Row(
      children: [
        primary,
        const SizedBox(width: Spacing.sm),
        OutlinedButton(
          onPressed: busy ? null : onSecondary,
          child: Text(secondaryLabel!),
        ),
      ],
    );
  }
}

/// Whose row this is. When a [slot] is given the avatar wears that carer's
/// calendar identity — the same fill, the same texture — so the person is
/// recognisable across the grid, the legend and every list that names them.
class AppAvatar extends StatelessWidget {
  final String initials;
  final SlotColors? slot;
  final double radius;

  const AppAvatar({
    super.key,
    required this.initials,
    this.slot,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final tone = slot?.tone;
    // U-32 (TalkBack, 18/09/2026): the initial is decoration — the name is
    // always beside it — and the reader heard "I" before "Irineu…" on every
    // roster card and on the account button.
    final label = ExcludeSemantics(
      child: Text(
        initials,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: tone?.onSolid,
              fontSize: radius * 0.7,
            ),
      ),
    );
    if (slot == null) return CircleAvatar(radius: radius, child: label);
    return CircleAvatar(
      radius: radius,
      backgroundColor: tone!.solid,
      child: label,
    );
  }
}

/// U-37 — one field for a time of day, filled by the platform's own picker.
///
/// The three sheets that ask for a handoff time used to ask it as TWO
/// `DropdownButtonFormField`s (hour 0–23, minute 0–59): the Blazor `<select>`
/// pair ported literally. On a phone the minute list is ~60 rows tall, so
/// picking "30" is a scroll of three screens, and the pair reads as two
/// questions when it is one. `showTimePicker` is exactly the platform
/// improvement the "parity is the floor" rule authorises: 12/24 h follows the
/// session locale (`MaterialApp.locale`), so the dial agrees with what
/// `formatTimeString` renders on the read side.
///
/// The wire format never enters here. The field speaks [TimeOfDay]; the sheet
/// keeps writing `HH:mm:00`, byte-identical to what the dropdowns produced.
///
/// The label, the optional marker and the ⓘ ride an [AppFieldLabel] above the
/// control, the convention for every control that is not an [AppTextField];
/// [trailing] sits at the far end of that label row — the bulk sheet parks its
/// *Limpar* checkbox there. Words come from the caller: the catalog owns them.
class AppTimeField extends StatelessWidget {
  final String label;
  final String? info;
  final String? optionalLabel;
  final Widget? trailing;

  /// The value shown, or null for "no time". Clearing reports null through
  /// [onChanged] — the "--" option the dropdowns had, now one tap on the ✕.
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay?> onChanged;

  /// What the field says while it holds no time.
  final String emptyText;

  /// The tooltip and accessible name of the ✕ that clears the value.
  /// Null draws no ✕: a field that always holds a time (F-134's quiet hours).
  final String? clearLabel;

  /// Renders [value] in the reader's format — the sheets pass the catalog's
  /// `formatTime`, so "18:00" and "6:00 PM" are decided in one place.
  final String Function(TimeOfDay) formatValue;
  final bool enabled;

  /// Goes on the tappable control itself, where the widget and E2E finders
  /// look for it.
  final Key? fieldKey;

  /// U-55: a validation message that belongs to THIS field (U-38 — a field's
  /// validation stays on the field), drawn by the decoration like any input.
  final String? errorText;

  /// The label on the field's border, like a text field's, instead of a line
  /// above it — the compact day sheet (owner's validation, 25/09/2026).
  final bool labelOnFrame;

  const AppTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.emptyText = '',
    this.clearLabel,
    required this.formatValue,
    this.info,
    this.optionalLabel,
    this.trailing,
    this.enabled = true,
    this.fieldKey,
    this.errorText,
    this.labelOnFrame = false,
  });

  Future<void> _pick(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: value ?? TimeOfDay.now(),
      helpText: label,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final labelRow =
        AppFieldLabel(label, info: info, optionalLabel: optionalLabel);
    final current = value;
    final display = current == null ? emptyText : formatValue(current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (labelOnFrame)
          const SizedBox.shrink()
        else if (trailing == null)
          labelRow
        else
          Row(children: [Expanded(child: labelRow), trailing!]),
        Semantics(
          button: true,
          enabled: enabled,
          label: label,
          value: display,
          child: InkWell(
            key: fieldKey,
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: enabled ? () => _pick(context) : null,
            child: InputDecorator(
              isEmpty: current == null,
              decoration: InputDecoration(
                enabled: enabled,
                label: labelOnFrame
                    ? AppFrameLabel(label,
                        info: info, optionalLabel: optionalLabel)
                    : null,
                hintText: emptyText,
                errorText: errorText,
                // A sentence, not a word: at 360 dp one line ellipsizes it.
                errorMaxLines: 3,
                prefixIcon: const Icon(Icons.schedule_outlined),
                suffixIcon: current == null || clearLabel == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: clearLabel,
                        onPressed: enabled ? () => onChanged(null) : null,
                      ),
              ),
              child: current == null
                  ? null
                  : Text(display, style: textTheme.bodyLarge),
            ),
          ),
        ),
      ],
    );
  }
}

/// One choice of a short list, its consequence under it when it has one, as a
/// single tap target (F-52's sheets, the F-122 reminder).
///
/// U-32: the row is ONE semantics node — the mark, the label and the sentence
/// are one thing the eye reads, and three nodes would make a screen reader
/// announce a control with no idea what it does. The [detail] is part of that
/// node, not decoration: "Alguém pode ficar com a criança hoje?" announced
/// alone tells a blind reader nothing about the swap it can produce.
///
/// The mark is an `Icon`, not a `Radio`: `Radio.groupValue`/`onChanged` are
/// deprecated in favour of a `RadioGroup` ancestor, and the app lane fails on
/// an info. `inMutuallyExclusiveGroup` + `selected` is what carries the radio
/// MEANING anyway — the widget only ever drew the dot.
class AppRadioRow extends StatelessWidget {
  final String label;
  final String? detail;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelected;

  const AppRadioRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.detail,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final ink = enabled ? null : tokens.textMuted;
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        selected: selected,
        enabled: enabled,
        child: InkWell(
          onTap: enabled ? onSelected : null,
          borderRadius: BorderRadius.circular(Radii.md),
          child: ConstrainedBox(
            // U-32: a tap target is 48 dp even when its text is short.
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
              child: Row(
                crossAxisAlignment: detail == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 20,
                    color: enabled && selected
                        ? theme.colorScheme.primary
                        : tokens.textMuted,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: ink)),
                        if (detail case final detail?) ...[
                          const SizedBox(height: Spacing.xs / 2),
                          Text(detail,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: ink ?? tokens.textMuted)),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
