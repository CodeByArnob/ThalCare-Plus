import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/services/haptic_service.dart';
import '../../core/theme/app_theme.dart';
import '../models/app_models.dart';
import 'app_widgets.dart';

typedef MedicalSuggestionLoader =
    List<MedicalContactDirectoryEntry> Function(
      MedicalContactType type,
      String query,
    );
typedef MedicalContactSectionLoader =
    List<String> Function(MedicalContactType type);

class SmartMedicalSelector extends StatelessWidget {
  const SmartMedicalSelector({
    super.key,
    required this.label,
    required this.controller,
    required this.type,
    required this.loadSuggestions,
    required this.loadRecent,
    required this.loadFrequent,
    required this.onSelected,
  });

  final String label;
  final TextEditingController controller;
  final MedicalContactType type;
  final MedicalSuggestionLoader loadSuggestions;
  final MedicalContactSectionLoader loadRecent;
  final MedicalContactSectionLoader loadFrequent;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      readOnly: true,
      showCursor: false,
      keyboardType: TextInputType.none,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.search_rounded),
      ),
      onTap: () => _openSelector(context),
    );
  }

  Future<void> _openSelector(BuildContext context) async {
    AppHaptics.selection();
    final selected = await showPremiumBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _SmartMedicalSelectorSheet(
        title: label,
        initialValue: controller.text,
        type: type,
        loadSuggestions: loadSuggestions,
        loadRecent: loadRecent,
        loadFrequent: loadFrequent,
      ),
    );
    if (selected == null) return;
    controller.text = selected;
    onSelected(selected);
  }
}

class _SmartMedicalSelectorSheet extends StatefulWidget {
  const _SmartMedicalSelectorSheet({
    required this.title,
    required this.initialValue,
    required this.type,
    required this.loadSuggestions,
    required this.loadRecent,
    required this.loadFrequent,
  });

  final String title;
  final String initialValue;
  final MedicalContactType type;
  final MedicalSuggestionLoader loadSuggestions;
  final MedicalContactSectionLoader loadRecent;
  final MedicalContactSectionLoader loadFrequent;

  @override
  State<_SmartMedicalSelectorSheet> createState() =>
      _SmartMedicalSelectorSheetState();
}

class _SmartMedicalSelectorSheetState
    extends State<_SmartMedicalSelectorSheet> {
  late final TextEditingController _search;
  Timer? _debounce;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.initialValue);
    _query = widget.initialValue;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final recent = widget.loadRecent(widget.type);
    final frequent = widget.loadFrequent(widget.type);
    final suggestions = widget.loadSuggestions(widget.type, _query);
    final visible = _withoutDuplicates(suggestions);
    return AnimatedPadding(
      duration: AppMotion.fast,
      curve: AppMotion.standardCurve,
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w900,
                      fontSize: 22,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _search,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: widget.type == MedicalContactType.doctor
                          ? 'Search or type doctor name'
                          : 'Search or type hospital name',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.trim().isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              onPressed: () {
                                AppHaptics.selection();
                                _search.clear();
                                _updateQuery('');
                              },
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                    onChanged: (value) {
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 90),
                        () => _updateQuery(value),
                      );
                    },
                    onSubmitted: _selectCustom,
                  ),
                  const SizedBox(height: 10),
                  if (_search.text.trim().isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(Icons.edit_rounded, size: 17),
                        label: Text('Use "${_search.text.trim()}"'),
                        onPressed: () => _selectCustom(_search.text),
                      ),
                    ),
                  if (_query.trim().isEmpty) ...[
                    _ChipSection(
                      title: widget.type == MedicalContactType.doctor
                          ? 'Recent Doctors'
                          : 'Recent Hospitals',
                      values: recent,
                      icon: Icons.history_rounded,
                      onTap: _select,
                    ),
                    _ChipSection(
                      title: widget.type == MedicalContactType.doctor
                          ? 'Favorite Doctors'
                          : 'Favorite Hospitals',
                      values: frequent,
                      icon: Icons.favorite_rounded,
                      onTap: _select,
                    ),
                    _ChipSection(
                      title: widget.type == MedicalContactType.doctor
                          ? 'Suggested Hematologists'
                          : 'Suggested Thalassemia Centers',
                      values: suggestions
                          .take(6)
                          .map((entry) => entry.name)
                          .toList(),
                      icon: widget.type == MedicalContactType.doctor
                          ? Icons.medical_services_rounded
                          : Icons.local_hospital_rounded,
                      onTap: _select,
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 9),
              child: Text(
                _query.trim().isEmpty
                    ? (widget.type == MedicalContactType.doctor
                          ? 'ALL HEMATOLOGISTS'
                          : 'ALL HOSPITALS')
                    : 'SEARCH RESULTS',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
              ),
            ),
            Expanded(
              child: visible.isEmpty
                  ? _EmptySearch(
                      query: _query,
                      onAddCustom: () => _selectCustom(_search.text),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final value = visible[index];
                        return ListTile(
                          leading: Icon(
                            widget.type == MedicalContactType.doctor
                                ? Icons.medical_services_rounded
                                : Icons.local_hospital_rounded,
                            color: AppColors.brand,
                          ),
                          title: Text(
                            value.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.text,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            value.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.slate,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFFCBD5E1),
                          ),
                          onTap: () => _select(value.name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _updateQuery(String value) {
    if (!mounted) return;
    setState(() => _query = value);
  }

  void _select(String value) {
    AppHaptics.selection();
    Navigator.pop(context, value.trim());
  }

  void _selectCustom(String value) {
    final clean = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return;
    _select(clean);
  }

  List<MedicalContactDirectoryEntry> _withoutDuplicates(
    List<MedicalContactDirectoryEntry> values,
  ) {
    final seen = <String>{};
    final result = <MedicalContactDirectoryEntry>[];
    for (final value in values) {
      final clean = value.name.trim();
      if (clean.isEmpty) continue;
      if (!seen.add(clean.toLowerCase())) continue;
      result.add(value);
    }
    return result;
  }
}

class _ChipSection extends StatelessWidget {
  const _ChipSection({
    required this.title,
    required this.values,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final List<String> values;
  final IconData icon;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: values
                .take(8)
                .map(
                  (value) => ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(icon, size: 16),
                    label: Text(value, overflow: TextOverflow.ellipsis),
                    onPressed: () => onTap(value),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _EmptySearch extends StatelessWidget {
  const _EmptySearch({required this.query, required this.onAddCustom});

  final String query;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            query.trim().isEmpty
                ? 'Start typing to search'
                : 'Doctor or hospital not found',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (query.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Add Custom Entry'),
              onPressed: onAddCustom,
            ),
          ],
        ],
      ),
    ),
  );
}
