import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../models/pod_config.dart';
import '../providers/pod_provider.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_widgets.dart';
import 'widgets/config_form_sections.dart';
import 'widgets/image_picker_card.dart';
import '../utils/display_names.dart';
import '../utils/language.dart';

class AddConfigScreen extends StatefulWidget {
  final PodConfig? configToEdit;

  /// Isi form dari config lama, tapi simpan sebagai entri baru (id baru,
  /// tanggal hari ini, aktif).
  final PodConfig? prefillFrom;
  const AddConfigScreen({super.key, this.configToEdit, this.prefillFrom});

  @override
  State<AddConfigScreen> createState() => _AddConfigScreenState();
}

class _AddConfigScreenState extends State<AddConfigScreen> {
  final _formKey = GlobalKey<FormState>();
  AutovalidateMode _autovalidate = AutovalidateMode.disabled;

  // Kunci + fokus field wajib, urut sesuai posisi di layar.
  final _customDeviceKey = GlobalKey<FormFieldState<String>>();
  final _liquidKey = GlobalKey<FormFieldState<String>>();
  final _resistanceKey = GlobalKey<FormFieldState<String>>();
  final _wattageKey = GlobalKey<FormFieldState<String>>();
  final _customDeviceFocus = FocusNode();
  final _liquidFocus = FocusNode();
  final _resistanceFocus = FocusNode();
  final _wattageFocus = FocusNode();

  late TextEditingController _liquidController;
  late TextEditingController _resistanceController;
  late TextEditingController _wattageController;
  late TextEditingController _priceController;
  late TextEditingController _podPriceController;
  late TextEditingController _customDeviceController;
  late TextEditingController _notesController;

  // Nama liquid yang sudah di-debounce untuk hint riwayat/setup terbaik.
  Timer? _nameDebounce;
  String _debouncedName = '';

  String _airflow = 'Setengah';
  double _rating = 3.0;
  DateTime _selectedDate = DateTime.now();

  // KITA UBAH VARIABEL INI MENJADI STRING AGAR BISA MENYIMPAN LINK INTERNET ATAU PATH LOKAL
  String? _currentImagePath;

  List<String> _selectedTags = [];
  final List<String> _availableTags = [
    'Fruity',
    'Creamy',
    'Mint',
    'Tobacco',
    'Pastry',
    'Beverage',
  ];

  String _selectedDevice = 'Oxva Nexlim';
  final List<String> _deviceOptions = [
    'Oxva Nexlim',
    'Oxva Xlim Ultra 3',
    'Thelema Nano Lost Vape',
    'Lainnya',
  ];

  @override
  void initState() {
    super.initState();
    final isEdit = widget.configToEdit != null;
    final source = widget.configToEdit ?? widget.prefillFrom;

    _liquidController = TextEditingController(text: source?.liquidName ?? '');
    _resistanceController = TextEditingController(
      text: source?.resistance.toString() ?? '',
    );
    _wattageController = TextEditingController(
      text: source?.optimalWattage.toString() ?? '',
    );
    _priceController = TextEditingController(
      text: source?.price.toInt().toString() ?? '',
    );
    _podPriceController = TextEditingController(
      text: (source?.podPrice ?? 0) > 0 ? source!.podPrice.toInt().toString() : '',
    );
    _customDeviceController = TextEditingController();
    _debouncedName = _liquidController.text;
    // "Pakai lagi" tidak menyalin catatan: sesi baru = kesan baru.
    _notesController =
        TextEditingController(text: isEdit ? (source?.notes ?? '') : '');

    if (source != null) {
      _airflow = source.airflowLevel;
      _rating = source.flavorRating;
      // Entri baru dari riwayat selalu mulai hari ini.
      if (isEdit) _selectedDate = source.dateStarted;
      _selectedTags = List.from(source.flavorTags);

      // LANGSUNG MASUKKAN PATH ATAU LINK DARI DATABASE
      _currentImagePath = source.imagePath;

      if (_deviceOptions.contains(source.deviceName)) {
        _selectedDevice = source.deviceName;
      } else {
        _selectedDevice = 'Lainnya';
        _customDeviceController.text = source.deviceName;
      }
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      // Data impor bisa lebih tua dari 2020; date picker menolak itu.
      firstDate: _selectedDate.isBefore(DateTime(2020))
          ? _selectedDate
          : DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 1280,
      maxHeight: 1280,
    );

    if (pickedFile != null) {
      setState(() {
        _currentImagePath = pickedFile.path;
      });
    }
  }

  void _showImageSourceDialog() {
    showImageSourceSheet(
      context: context,
      hasImage: _currentImagePath != null,
      onCamera: () => _pickImage(ImageSource.camera),
      onGallery: () => _pickImage(ImageSource.gallery),
      onRemove: () => setState(() => _currentImagePath = null),
    );
  }

  void _scrollToFirstError() {
    final fields = [
      (_customDeviceKey, _customDeviceFocus),
      (_liquidKey, _liquidFocus),
      (_resistanceKey, _resistanceFocus),
      (_wattageKey, _wattageFocus),
    ];
    for (final (key, focus) in fields) {
      final ctx = key.currentContext;
      if (key.currentState?.hasError == true && ctx != null) {
        HapticFeedback.lightImpact();
        Scrollable.ensureVisible(
          ctx,
          duration: Motion.normal,
          curve: Motion.curve,
          alignment: 0.2,
        );
        focus.requestFocus();
        return;
      }
    }
  }

  void _saveData() async {
    if (!_formKey.currentState!.validate()) {
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToFirstError(),
      );
      return;
    }
    {
      final finalDeviceName = _selectedDevice == 'Lainnya'
          ? _customDeviceController.text.trim()
          : _selectedDevice;

      final provider = Provider.of<PodProvider>(context, listen: false);
      final myUserId = provider.currentUserId;

      if (myUserId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(tr('Sesi terputus. Silakan masuk lagi.', 'Your session ended. Sign in again.')),
          ),
        );
        return;
      }

      final newData = PodConfig(
        id: widget.configToEdit?.id ?? DateTime.now().toString(),
        userId: myUserId,
        deviceName: finalDeviceName,
        resistance: parseDecimal(_resistanceController.text)!,
        liquidName: _liquidController.text.trim(),
        optimalWattage: int.parse(_wattageController.text),
        airflowLevel: _airflow,
        flavorRating: _rating,
        dateStarted: _selectedDate,
        price: _priceController.text.isEmpty
            ? 0.0
            : double.parse(_priceController.text),
        podPrice: _podPriceController.text.isEmpty
            ? 0.0
            : double.parse(_podPriceController.text),
        imagePath: _currentImagePath, // <--- MASUKKAN PATH/LINK TERBARU
        flavorTags: _selectedTags,
        notes: _notesController.text.trim(),
      );

      if (widget.configToEdit != null) {
        provider.updateConfig(
          newData,
        ); // Memanggil updateConfig dengan data baru
      } else {
        provider.addConfig(newData);
      }

      // The dialog closes itself; only pop this form afterwards.
      await showSuccessAnimation(
        context,
        widget.configToEdit != null
            ? tr('Data diperbarui!', 'Changes saved!')
            : tr('Berhasil disimpan!', 'Saved!'),
      );
      if (mounted) Navigator.pop(context);
    }
  }

  double get _totalPreview =>
      (double.tryParse(_priceController.text) ?? 0) +
      (double.tryParse(_podPriceController.text) ?? 0);

  Widget _priceField(TextEditingController c, String label) => TextFormField(
        controller: c,
        style: context.text.bodyMedium
            ?.copyWith(fontFeatures: AppTokens.tabular),
        decoration: InputDecoration(labelText: label, prefixText: 'Rp '),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => setState(() {}),
      );

  void _applyBest(BestSetup best) {
    setState(() {
      _resistanceController.text = best.resistance.toString();
      _wattageController.text = best.wattage.toString();
      if (airflowValues.contains(best.airflow)) {
        _airflow = best.airflow;
      }
      if (best.deviceName != 'Lainnya' &&
          _deviceOptions.contains(best.deviceName)) {
        _selectedDevice = best.deviceName;
        _customDeviceController.clear();
      }
    });
  }

  Widget _buildHistoryHint() {
    final provider = context.read<PodProvider>();
    final excludeId = widget.configToEdit?.id;
    final history = provider.historyFor(_debouncedName, excludeId: excludeId);
    if (history == null) return const SizedBox.shrink();
    final best = provider.bestSetupFor(_debouncedName, excludeId: excludeId);
    final t = context.tokens;
    final d = best?.date;
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Riwayat: ${history.count}x dicatat • rating terakhir ${history.lastRating}',
                'History: logged ${plural(history.count, 'time')} • last rating ${history.lastRating}'),
            style: context.text.bodySmall?.copyWith(color: context.scheme.primary),
          ),
          if (best != null && d != null && widget.configToEdit == null) ...[
            const SizedBox(height: Sp.s),
            Container(
              padding: const EdgeInsets.all(Sp.m),
              decoration: BoxDecoration(
                color: t.accentSoft,
                borderRadius: Rd.fieldR,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${tr('Setup terbaik', 'Best setup')}: '
                    '${best.resistance} Ω • ${best.wattage} W • '
                    '${airflowName(best.airflow)} • ★${best.rating} '
                    '(${deviceLabel(best.deviceName)}, ${formatDate(d)})',
                    style: context.text.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (best.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: Sp.xs),
                    Text(best.notes.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                            color: t.textSecondary,
                            fontStyle: FontStyle.italic)),
                  ],
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _applyBest(best),
                      child: Text(tr('Pakai setelan ini', 'Use this setup')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _liquidController.dispose();
    _resistanceController.dispose();
    _wattageController.dispose();
    _priceController.dispose();
    _podPriceController.dispose();
    _customDeviceController.dispose();
    _notesController.dispose();
    _nameDebounce?.cancel();
    _customDeviceFocus.dispose();
    _liquidFocus.dispose();
    _resistanceFocus.dispose();
    _wattageFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.configToEdit != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit
            ? tr('Edit setingan', 'Edit setup')
            : tr('Catat setingan baru', 'New setup')),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: _autovalidate,
        child: MaxWidth(
          width: 640,
          // Not a lazy ListView: every field must be built so Form.validate()
          // sees them all, even on short screens.
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(Sp.l, Sp.s, Sp.l, Sp.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ImagePickerCard(
                  imagePath: _currentImagePath,
                  onTap: _showImageSourceDialog,
                ),
                const SizedBox(height: Sp.xl),
                FormSection(
                  label: tr('Perangkat', 'Device'),
                  children: [
                    DeviceSelector(
                      selectedDevice: _selectedDevice,
                      options: _deviceOptions,
                      customController: _customDeviceController,
                      customFieldKey: _customDeviceKey,
                      customFocusNode: _customDeviceFocus,
                      onChanged: (value) => setState(() {
                        _selectedDevice = value;
                        if (_selectedDevice != 'Lainnya') {
                          _customDeviceController.clear();
                        }
                      }),
                    ),
                    const SizedBox(height: Sp.m),
                    StartDateCard(date: _selectedDate, onTap: _pickDate),
                  ],
                ),
                const SizedBox(height: Sp.xl),
                FormSection(
                  label: 'Liquid',
                  children: [
                    TextFormField(
                      key: _liquidKey,
                      focusNode: _liquidFocus,
                      controller: _liquidController,
                      decoration: InputDecoration(
                        labelText: tr('Nama liquid', 'Liquid name'),
                      ),
                      validator: (value) =>
                          value!.trim().isEmpty ? tr('Wajib diisi', 'Required') : null,
                      onChanged: (v) {
                        _nameDebounce?.cancel();
                        _nameDebounce =
                            Timer(const Duration(milliseconds: 250), () {
                          if (mounted) setState(() => _debouncedName = v);
                        });
                      },
                    ),
                    _buildHistoryHint(),
                    const SizedBox(height: Sp.l),
                    FlavorTagSelector(
                      availableTags: _availableTags,
                      selectedTags: _selectedTags,
                      onToggle: (tag, selected) => setState(() {
                        if (selected) {
                          _selectedTags.add(tag);
                        } else {
                          _selectedTags.remove(tag);
                        }
                      }),
                    ),
                    const SizedBox(height: Sp.l),
                    TextFormField(
                      controller: _notesController,
                      decoration: InputDecoration(
                        labelText: tr('Catatan rasa (opsional)', 'Tasting notes (optional)'),
                        alignLabelWithHint: true,
                      ),
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 500,
                    ),
                    const SizedBox(height: Sp.l),
                    // Stacked full width: side by side the labels were
                    // truncated on 360 dp phones.
                    _priceField(_priceController, tr('Harga liquid', 'Liquid price')),
                    const SizedBox(height: Sp.m),
                    _priceField(_podPriceController, tr('Harga cartridge/coil', 'Cartridge/coil price')),
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 4),
                      child: Text(
                        'Total: ${formatRupiah(_totalPreview)}',
                        style: context.text.bodySmall?.copyWith(
                            color: context.tokens.textSecondary,
                            fontFeatures: AppTokens.tabular),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Sp.xl),
                FormSection(
                  label: tr('Setelan', 'Settings'),
                  children: [
                    ResistanceWattageRow(
                      resistanceController: _resistanceController,
                      wattageController: _wattageController,
                      resistanceKey: _resistanceKey,
                      wattageKey: _wattageKey,
                      resistanceFocus: _resistanceFocus,
                      wattageFocus: _wattageFocus,
                    ),
                    const SizedBox(height: Sp.m),
                    AirflowAndRatingSection(
                      airflow: _airflow,
                      rating: _rating,
                      onAirflowChanged: (val) => setState(() => _airflow = val),
                      onRatingChanged: (val) => setState(() => _rating = val),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(Sp.l, Sp.m, Sp.l, Sp.m),
          decoration: BoxDecoration(
            color: context.scheme.surface,
            border: Border(top: BorderSide(color: context.tokens.outline)),
          ),
          child: MaxWidth(
            width: 640,
            child: FilledButton(
              onPressed: _saveData,
              child: Text(isEdit
                  ? tr('Simpan perubahan', 'Save changes')
                  : tr('Simpan setingan', 'Save setup')),
            ),
          ),
        ),
      ),
    );
  }
}
