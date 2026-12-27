import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_spacing.dart';
import '../../theme/app_tokens.dart';
import '../../utils/display_names.dart';
import '../../utils/language.dart';
import '../../utils/ui_helpers.dart';
import '../../widgets/app_widgets.dart';

/// Kartu bagian form dengan label bagian.
class FormSection extends StatelessWidget {
  final String label;
  final List<Widget> children;
  const FormSection({super.key, required this.label, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Sp.xs),
          child: SectionLabel(label),
        ),
        AppCard(
          padding: const EdgeInsets.all(Sp.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Dropdown device + kolom nama device kustom ketika memilih "Lainnya".
class DeviceSelector extends StatelessWidget {
  final String selectedDevice;
  final List<String> options;
  final TextEditingController customController;
  final ValueChanged<String> onChanged;
  final Key? customFieldKey;
  final FocusNode? customFocusNode;

  const DeviceSelector({
    super.key,
    this.customFieldKey,
    this.customFocusNode,
    required this.selectedDevice,
    required this.options,
    required this.customController,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: selectedDevice,
          // Nama panjang tidak boleh meluber di 360 dp atau huruf besar.
          isExpanded: true,
          borderRadius: Rd.fieldR,
          decoration: const InputDecoration(
            labelText: 'Device / pod',
            prefixIcon: Icon(Icons.devices_other_rounded),
          ),
          items: [
            for (final d in options) DropdownMenuItem(
                  value: d,
                  child: Text(deviceLabel(d),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => onChanged(v!),
        ),
        AnimatedSize(
          duration: Motion.fast,
          curve: Motion.curve,
          alignment: Alignment.topCenter,
          child: selectedDevice == 'Lainnya'
              ? Padding(
                  padding: const EdgeInsets.only(top: Sp.m),
                  child: TextFormField(
                    key: customFieldKey,
                    focusNode: customFocusNode,
                    controller: customController,
                    decoration: InputDecoration(
                      labelText: tr('Nama device baru', 'New device name'),
                      prefixIcon: const Icon(Icons.edit_outlined),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? tr('Nama device tidak boleh kosong', 'Enter a device name')
                        : null,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// Baris tanggal mulai pakai.
class StartDateCard extends StatelessWidget {
  final DateTime date;
  final VoidCallback onTap;

  const StartDateCard({super.key, required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.surfaceRaised,
      borderRadius: Rd.fieldR,
      child: InkWell(
        borderRadius: Rd.fieldR,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.l, vertical: Sp.m),
          child: Row(children: [
            Icon(Icons.calendar_month_outlined, color: t.textSecondary),
            const SizedBox(width: Sp.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Tanggal mulai pakai', 'First used on'),
                      style: context.text.bodySmall),
                  Text(formatDate(date),
                      style: context.text.titleSmall
                          ?.copyWith(fontFeatures: AppTokens.tabular)),
                ],
              ),
            ),
            Icon(Icons.edit_calendar_outlined, color: t.textSecondary),
          ]),
        ),
      ),
    );
  }
}

/// Pilihan karakter rasa (FilterChip).
class FlavorTagSelector extends StatelessWidget {
  final List<String> availableTags;
  final List<String> selectedTags;
  final void Function(String tag, bool selected) onToggle;

  const FlavorTagSelector({
    super.key,
    required this.availableTags,
    required this.selectedTags,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Karakter rasa (pilih satu atau lebih)', 'Flavor profile (pick one or more)'),
            style: context.text.labelLarge),
        const SizedBox(height: Sp.m),
        Wrap(
          spacing: Sp.s,
          runSpacing: Sp.s,
          children: [
            for (final tag in availableTags)
              FilterChip(
                label: Text(tag,
                    style: TextStyle(
                        color: selectedTags.contains(tag)
                            ? context.scheme.primary
                            : null)),
                selected: selectedTags.contains(tag),
                side: BorderSide(
                    color: selectedTags.contains(tag)
                        ? context.scheme.primary
                        : context.tokens.outline),
                onSelected: (s) => onToggle(tag, s),
              ),
          ],
        ),
      ],
    );
  }
}

/// Dialog animasi sukses setelah menyimpan data.
Future<void> showSuccessAnimation(BuildContext context, String message) {
  return showActionAnimation(
      context, message, Icons.check_rounded, context.tokens.success);
}

/// Angka desimal dari input pengguna; keyboard Indonesia memakai koma.
double? parseDecimal(String text) =>
    double.tryParse(text.trim().replaceAll(',', '.'));

/// Baris input Resistance + Wattage.
class ResistanceWattageRow extends StatelessWidget {
  final TextEditingController resistanceController;
  final TextEditingController wattageController;
  final Key? resistanceKey;
  final Key? wattageKey;
  final FocusNode? resistanceFocus;
  final FocusNode? wattageFocus;

  const ResistanceWattageRow(
      {super.key,
      required this.resistanceController,
      required this.wattageController,
      this.resistanceKey,
      this.wattageKey,
      this.resistanceFocus,
      this.wattageFocus});

  @override
  Widget build(BuildContext context) {
    final numStyle =
        context.text.bodyMedium?.copyWith(fontFeatures: AppTokens.tabular);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            key: resistanceKey,
            focusNode: resistanceFocus,
            controller: resistanceController,
            style: numStyle,
            decoration: const InputDecoration(labelText: 'Resistance', suffixText: 'Ω'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (v) => v!.trim().isEmpty
                ? tr('Wajib', 'Required')
                : ((parseDecimal(v) ?? 0) > 0
                    ? null
                    : tr('Angka tidak valid', 'Invalid number')),
          ),
        ),
        const SizedBox(width: Sp.m),
        Expanded(
          child: TextFormField(
            key: wattageKey,
            focusNode: wattageFocus,
            controller: wattageController,
            style: numStyle,
            decoration: const InputDecoration(labelText: 'Wattage', suffixText: 'W'),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (v) => v!.isEmpty ? tr('Wajib', 'Required') : null,
          ),
        ),
      ],
    );
  }
}

/// Dropdown airflow dan slider rating rasa.
class AirflowAndRatingSection extends StatelessWidget {
  final String airflow;
  final double rating;
  final ValueChanged<String> onAirflowChanged;
  final ValueChanged<double> onRatingChanged;

  const AirflowAndRatingSection({
    super.key,
    required this.airflow,
    required this.rating,
    required this.onAirflowChanged,
    required this.onRatingChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          // Key mengikuti nilai agar "Pakai setelan ini" ikut memperbarui dropdown.
          key: ValueKey(airflow),
          initialValue: airflow,
          isExpanded: true,
          borderRadius: Rd.fieldR,
          decoration: InputDecoration(
              labelText: tr('Posisi airflow', 'Airflow position'),
              prefixIcon: const Icon(Icons.air_rounded)),
          items: [
            // Data impor/cloud bisa berisi nilai lain; tetap harus ada di daftar.
            for (final e in {...airflowValues, airflow})
              DropdownMenuItem(
                  value: e,
                  child: Text(e.isEmpty
                      ? tr('Belum diisi', 'Not set')
                      : airflowName(e))),
          ],
          onChanged: (v) => onAirflowChanged(v!),
        ),
        const SizedBox(height: Sp.xl),
        Row(children: [
          Expanded(child: Text(tr('Rating rasa', 'Flavor rating'), style: context.text.labelLarge)),
          RatingStars(rating, size: 18),
          const SizedBox(width: Sp.s),
          Text(rating.toStringAsFixed(1),
              style: context.text.titleSmall
                  ?.copyWith(fontFeatures: AppTokens.tabular)),
        ]),
        Slider(
          // Rating 0 (belum dinilai) tetap tersimpan sampai slider digeser.
          value: rating.clamp(1.0, 5.0),
          semanticFormatterCallback: (v) =>
              tr('Rating ${v.toStringAsFixed(1)} dari 5',
                  'Rating ${v.toStringAsFixed(1)} out of 5'),
          min: 1.0,
          max: 5.0,
          divisions: 40,
          label: rating.toStringAsFixed(1),
          onChanged: (v) => onRatingChanged(double.parse(v.toStringAsFixed(1))),
        ),
      ],
    );
  }
}
