import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/fields/models.dart';
import '../../l10n/strings.dart';
import 'farm_icons.dart';
import 'widgets.dart';
import 'kit.dart';

/// Parts shared by the screens of field works: the moving picture at the top,
/// the big dose with its buttons, the buttons at the bottom and the stamp after
/// saving.
enum Scene { spray, spread, sow, drive, harvest }

/// A short animation that says what the form is about. It plays a few times
/// and rests, and stays still when animations are switched off.
class WorkScene extends StatelessWidget {
  const WorkScene(this.scene, {super.key});

  final Scene scene;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget picture(double v) => _picture(v, colors);
    return ExcludeSemantics(
      child: Container(
        height: 110,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          border: Border.all(color: colors.outlineVariant, width: 2),
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: MediaQuery.disableAnimationsOf(context)
            ? picture(0.6)
            : TweenAnimationBuilder<double>(
                // a new picture starts from the beginning
                key: ValueKey(scene),
                tween: Tween(begin: 0, end: 4),
                duration: const Duration(milliseconds: 6400),
                builder: (_, v, _) => picture(v),
              ),
      ),
    );
  }

  Widget _picture(double v, ColorScheme colors) {
    final phase = v % 1;
    Widget icon(String name, [double size = 74]) =>
        FarmIcon(name, size: size, color: colors.onSurface);
    Widget falling(Color color, double width, double height) => Stack(
      children: [
        for (var i = 0; i < 9; i++)
          Align(
            alignment: Alignment(
              -0.05 + i * 0.09,
              -0.6 + ((phase + i * 0.17) % 1) * 1.5,
            ),
            child: Opacity(
              opacity: 1 - (phase + i * 0.17) % 1,
              child: Container(
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(width),
                ),
              ),
            ),
          ),
        Align(alignment: const Alignment(-0.45, 0), child: icon(_name, 76)),
      ],
    );
    return switch (scene) {
      Scene.spray => falling(colors.primary, 7, 13),
      Scene.spread => falling(const Color(0xFF8A6B45), 9, 9),
      Scene.sow => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 5; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Transform.scale(
                alignment: Alignment.bottomCenter,
                // grows one after another and stays grown
                scale: v >= 3
                    ? 1
                    : min(1, max(0.1, ((v - i * 0.15) % 1) / 0.6)),
                child: icon('seed', 44),
              ),
            ),
        ],
      ),
      Scene.drive => Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 22,
            child: Container(height: 3, color: const Color(0xFF8A6B45)),
          ),
          Align(
            alignment: Alignment(v >= 3.5 ? 0 : -1.2 + 2.4 * phase, 0.1),
            child: Icon(Icons.agriculture, size: 72, color: colors.onSurface),
          ),
        ],
      ),
      Scene.harvest => Center(
        child: Transform.rotate(
          alignment: Alignment.bottomCenter,
          angle: sin(v * 2 * pi) * 0.12,
          child: icon('harvest', 82),
        ),
      ),
    };
  }

  String get _name => scene == Scene.spray ? 'spray' : 'spread';
}

/// A number with large "less" and "more" buttons around it.
class NumberStep extends StatelessWidget {
  const NumberStep({
    super.key,
    required this.controller,
    required this.label,
    this.onChanged,
    this.validator,
    this.formatters,
    this.keyboard,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;
  final FormFieldValidator<String>? validator;
  final List<TextInputFormatter>? formatters;
  final TextInputType? keyboard;

  /// The next value: small numbers move in small steps.
  static String next(String text, int way) {
    final now = double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;
    // going down from 10 is already in the smaller steps
    final from = way < 0 ? now - 0.001 : now;
    final step = from < 1
        ? 0.1
        : from < 10
        ? 0.5
        : from < 50
        ? 1.0
        : from < 200
        ? 5.0
        : 10.0;
    final value = max(0.0, now + way * step);
    return value
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'\.?0+$'), '')
        .replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    Widget button(int way) => SizedBox(
      width: 60,
      height: 60,
      child: IconButton.outlined(
        tooltip: t(way < 0 ? 'step.less' : 'step.more'),
        iconSize: 30,
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 2,
          ),
        ),
        onPressed: () {
          controller.text = next(controller.text, way);
          onChanged?.call();
        },
        icon: Icon(way < 0 ? Icons.remove : Icons.add),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        button(-1),
        const SizedBox(width: 8),
        Expanded(
          child: TextFormField(
            controller: controller,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            keyboardType: keyboard ?? decimalKeyboard,
            inputFormatters: formatters ?? decimalInput,
            decoration: InputDecoration(labelText: label, errorMaxLines: 2),
            validator: validator,
            onChanged: (_) => onChanged?.call(),
          ),
        ),
        const SizedBox(width: 8),
        button(1),
      ],
    );
  }
}

/// The main action and "back", always in the same place at the bottom.
class FormFooter extends StatelessWidget {
  const FormFooter({
    super.key,
    this.label,
    this.onPressed,
    this.icon,
    this.back = true,
    this.onBack,
    this.mark = 'form.next',
  });

  /// What the guide calls the main button.
  final String mark;

  /// Back to the earlier step instead of leaving the page.
  final VoidCallback? onBack;

  /// False on a page of the menu, which has nowhere to go back to.
  final bool back;

  /// No label: the account may only look.
  final String? label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // a place of the menu has nowhere to go back to
    final leaves = onBack != null || (back && Navigator.canPop(context));
    if (label == null && !leaves) return const SizedBox.shrink();
    final goBack = OutlinedButton.icon(
      onPressed: onBack ?? () => Navigator.maybePop(context),
      icon: const Icon(Icons.arrow_back),
      label: Text(t('nav.back'), maxLines: 1),
    );
    final main = label == null
        ? null
        : TourMark(
            mark,
            child: icon == null
                ? FilledButton(
                    onPressed: onPressed,
                    child: Text(label!, textAlign: TextAlign.center),
                  )
                : FilledButton.icon(
                    onPressed: onPressed,
                    icon: Icon(icon),
                    label: Text(label!, textAlign: TextAlign.center),
                  ),
          );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Row(
              children: [
                if (main != null) ...[
                  if (leaves) ...[
                    Expanded(flex: 2, child: goBack),
                    const SizedBox(width: 10),
                  ],
                  Expanded(flex: 3, child: main),
                ] else
                  Expanded(child: goBack),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The stamp after a new entry, with a way to take it back.
class SavedPage extends StatelessWidget {
  const SavedPage({
    super.key,
    required this.title,
    required this.lines,
    this.undo,
  });

  final String title;
  final List<String> lines;

  /// Null when the account may not remove what it has added.
  final VoidCallback? undo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stamp = Icon(
      Icons.check_circle_outline,
      size: 130,
      color: colors.primary,
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('saved.title'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 210,
                alignment: Alignment.center,
                child: MediaQuery.disableAnimationsOf(context)
                    ? stamp
                    : TweenAnimationBuilder<double>(
                        tween: Tween(begin: 1, end: 0),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOut,
                        child: stamp,
                        builder: (_, left, child) => Opacity(
                          opacity: 1 - left,
                          child: Transform.rotate(
                            angle: -0.35 * left,
                            child: Transform.scale(
                              scale: 1 + left,
                              child: child,
                            ),
                          ),
                        ),
                      ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      for (final line in lines) Text(line),
                    ],
                  ),
                ),
              ),
              if (undo != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    undo!();
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(t('saved.undone'))));
                    Navigator.maybePop(context);
                  },
                  child: Text(t('saved.undo')),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: FilledButton(
            onPressed: () => Navigator.maybePop(context),
            child: Text(t('saved.done')),
          ),
        ),
      ),
    );
  }
}

/// Puts the stamp in place of the form, so "back" does not return to it.
void showSaved(
  BuildContext context, {
  required String title,
  required List<String> lines,
  VoidCallback? undo,
}) => Navigator.pushReplacement(
  context,
  MaterialPageRoute<void>(
    builder: (_) => SavedPage(title: title, lines: lines, undo: undo),
  ),
);

/// The date and the hectares under the title of a stamp.
String savedWhen(DateTime date, int area) =>
    '${formatDate(date)} · ${formatHectares(area)} ha';

/// The crops as chips to tap; a list to open only when there are very many.
class CropPick extends StatelessWidget {
  const CropPick({
    super.key,
    required this.label,
    required this.crops,
    required this.selected,
    required this.name,
    required this.onPick,
  });

  final String label;
  final List<Crop> crops;
  final String? selected;
  final String Function(Crop) name;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => FormField<String>(
    // checked against the choice of the form, not a copy of its own
    validator: (_) => selected == null ? t('error.required') : null,
    builder: (field) => InputDecorator(
      decoration: InputDecoration(labelText: label, errorText: field.errorText),
      child: crops.length > 8
          ? DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected,
                isExpanded: true,
                isDense: true,
                items: [
                  for (final c in crops)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text(name(c), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => onPick(v!),
              ),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in crops)
                  ChoiceChip(
                    label: Text(name(c)),
                    selected: c.id == selected,
                    onSelected: (_) => onPick(c.id),
                  ),
              ],
            ),
    ),
  );
}
