import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/care_chat/care_chat_models.dart';
import '../../core/care_chat/care_chat_text_utils.dart';
import '../../core/providers/medicine_provider.dart';
import '../../core/services/haptic_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/time_format.dart';
import '../../features/meds/meds_screen.dart';
import '../../features/reports/reports_screen.dart';
import '../../shared/models/app_models.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/liquid_glass.dart';
import 'care_chat_controller.dart';

class CareChatScreen extends StatefulWidget {
  const CareChatScreen({super.key});

  @override
  State<CareChatScreen> createState() => _CareChatScreenState();
}

class _CareChatScreenState extends State<CareChatScreen> {
  CareChatController? _controller;
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= CareChatController(
      provider: context.read<MedicineProvider>(),
      storage: context.read<StorageService>(),
    )..initialize();
  }

  CareChatController get controller => _controller!;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: AppMotion.standard,
        curve: AppMotion.standardCurve,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        _scrollToBottom();
        return Scaffold(
          backgroundColor: Colors.transparent,
          body: LiquidGlassBackdrop(
            child: Column(
              children: [
                GradientHeader(
                  kicker: 'Offline • Local data only',
                  title: 'CareChat',
                  back: () => Navigator.pop(context),
                ),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    children: [
                      if (controller.messages.isEmpty) ...[
                        _EmptyIntro(
                          onExample: _onQuickAction,
                          onUpload: _openAttachmentSheet,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _QuickActions(
                        onAction: _onQuickAction,
                        onUploadReport: _openAttachmentSheet,
                      ),
                      const SizedBox(height: 12),
                      for (final msg in controller.messages) ...[
                        _MessageBubble(msg: msg),
                        if (msg.cardType == 'action_success')
                          CareChatSuccessQuickActions(
                            msg: msg,
                            onOpenMedicines: () {
                              AppHaptics.selection();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const MedsScreen(),
                                ),
                              );
                            },
                            onOpenReports: () {
                              AppHaptics.selection();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ReportsScreen(),
                                ),
                              );
                            },
                            onViewReminder: () {
                              AppHaptics.selection();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const MedsScreen(),
                                ),
                              );
                            },
                          ),
                      ],
                      if (controller.isBusy)
                        _TypingIndicator(label: controller.busyLabel),
                      if (controller.saveFailed &&
                          controller.pendingAction != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            avatar: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Retry confirm'),
                            onPressed: () async {
                              AppHaptics.medium();
                              await controller.confirmPending();
                            },
                          ),
                        ),
                      if (controller.pendingAction != null)
                        _PendingCard(
                          action: controller.pendingAction!,
                          onConfirm: () async {
                            AppHaptics.medium();
                            await controller.confirmPending();
                          },
                          onCancel: () {
                            AppHaptics.light();
                            controller.cancelPending();
                          },
                          onEditLabDate:
                              controller.pendingAction!.labDraft != null
                              ? (date) => controller.updatePendingLabDate(date)
                              : null,
                          onEditLabHb:
                              controller.pendingAction!.labDraft != null
                              ? (hb) => controller.updatePendingLabHb(hb)
                              : null,
                          onEditLabReportType:
                              controller.pendingAction!.labDraft != null
                              ? (type) =>
                                    controller.updatePendingLabReportType(type)
                              : null,
                          onEditMedicineTime:
                              controller.pendingAction!.medicineDraft != null
                              ? (time, {weekday, removeWeekday}) =>
                                    controller.editPendingMedicineTime(
                                      time,
                                      weekday: weekday,
                                      removeWeekday: removeWeekday,
                                    )
                              : null,
                        ),
                    ],
                  ),
                ),
                _Composer(
                  controller: _input,
                  busy: controller.isBusy,
                  onSend: _send,
                  onAttachLab: _openAttachmentSheet,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _send() async {
    final text = _input.text;
    _input.clear();
    AppHaptics.light();
    await controller.sendUserMessage(text);
  }

  Future<void> _onQuickAction(String phrase) async {
    AppHaptics.selection();
    await controller.sendQuickAction(phrase);
  }

  Future<void> _openAttachmentSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Upload report',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'On-device only. Text PDFs, pasted text, or text files. No cloud OCR.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              _AttachTile(
                icon: Icons.picture_as_pdf_rounded,
                color: AppColors.red,
                title: 'PDF document',
                subtitle: 'Text PDFs only. Paste scanned report values.',
                enabled: true,
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
              _AttachTile(
                icon: Icons.paste_rounded,
                color: AppColors.blue,
                title: 'Paste or type report text',
                subtitle: 'Paste values copied from your lab app.',
                enabled: true,
                onTap: () => Navigator.pop(ctx, 'paste'),
              ),
              _AttachTile(
                icon: Icons.description_rounded,
                color: AppColors.slate,
                title: 'Pick .txt file',
                subtitle: 'UTF-8 plain text export from lab.',
                enabled: true,
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'paste') {
      final text = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final paste = TextEditingController();
          return AlertDialog(
            title: const Text('Lab report text'),
            content: TextField(
              controller: paste,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText:
                    'Paste or type visible lab values (on-device only). Example:\nHb 9.1 Ferritin 420 27/09/2026',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, paste.text),
                child: const Text('Preview'),
              ),
            ],
          );
        },
      );
      if (text == null || text.trim().isEmpty || !mounted) return;
      await controller.submitOcrOrPastedLabText(text);
    } else if (choice == 'file') {
      try {
        final result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['txt', 'json'],
        );
        if (result.isEmpty || !mounted) return;
        final file = result.first;
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        final text = String.fromCharCodes(bytes);
        if (text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read the selected file.')),
          );
          return;
        }
        await controller.submitOcrOrPastedLabText(text);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File pick cancelled or unavailable.')),
        );
      }
    } else if (choice == 'pdf') {
      await _pickReportPdf();
    }
  }

  Future<void> _pickReportPdf() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (result.isEmpty || !mounted) return;
      final bytes = await result.first.readAsBytes();
      if (!mounted) return;
      await controller.importPdfAttachment(bytes);
    } catch (_) {
      if (!mounted) return;
      await controller.submitUnreadableAttachment(
        'PDF pick cancelled or unavailable. Try a photo or paste the report text.',
      );
    }
  }
}

class _AttachTile extends StatelessWidget {
  const _AttachTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                PremiumIconSurface(
                  icon: icon,
                  color: enabled ? color : AppColors.muted,
                  size: 40,
                  iconSize: 20,
                  radius: 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: enabled ? AppColors.text : AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!enabled)
                  const Tooltip(
                    message: 'Offline OCR disabled for this upgrade.',
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyIntro extends StatelessWidget {
  const _EmptyIntro({required this.onExample, required this.onUpload});

  final ValueChanged<String> onExample;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    return CustomCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              PremiumBrandMark(size: 48),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome to CareChat',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: AppColors.text,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Your offline medical assistant — uses only your saved ThalCare+ records.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'CareChat works offline with your saved records. Tap a quick action or type below.',
            style: TextStyle(
              color: AppColors.slate,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                label: const Text('Hydrea 500 mg daily 8 PM'),
                onPressed: () => onExample('Hydrea 500 mg daily 8 pm reminder'),
              ),
              ActionChip(
                label: const Text('Latest Hb'),
                onPressed: () => onExample('Latest Hb'),
              ),
              ActionChip(
                label: const Text('Upload report text'),
                onPressed: onUpload,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onAction, required this.onUploadReport});

  final ValueChanged<String> onAction;
  final VoidCallback onUploadReport;

  static const _actions = [
    ('Add Medicine', 'add medicine quick'),
    ('Today\'s Medicines', 'আজকের ওষুধগুলো দেখাও'),
    ('Tomorrow\'s Medicines', 'tomorrow medicines'),
    ('Latest Hb', 'Latest Hb'),
    ('Latest Ferritin', 'Latest Ferritin'),
    ('Next Transfusion', 'পরের রক্তদান কবে'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final a in _actions)
          ActionChip(
            label: Text(a.$1),
            onPressed: () => onAction(a.$2),
            backgroundColor: AppColors.brandSoft.withValues(alpha: 0.55),
            side: BorderSide(color: AppColors.brand.withValues(alpha: 0.25)),
          ),
        ActionChip(
          label: const Text('Upload Report'),
          onPressed: onUploadReport,
          backgroundColor: AppColors.brandSoft.withValues(alpha: 0.55),
          side: BorderSide(color: AppColors.brand.withValues(alpha: 0.25)),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.msg});

  final CareChatMessage msg;

  @override
  Widget build(BuildContext context) {
    final isUser = msg.role == CareChatMessageRole.user;
    final align = isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final decoration = isUser
        ? BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.brand, AppColors.brandDeep],
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(7),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33059669),
                blurRadius: 18,
                spreadRadius: -6,
                offset: Offset(0, 8),
              ),
            ],
          )
        : BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFCFFFFFF), Color(0xFFF6FCF9)],
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(7),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
            border: Border.all(color: AppColors.border, width: 1.0),
            boxShadow: AppShadows.level1For(Brightness.light),
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: align,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.86,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: decoration,
            child: Text(
              msg.text,
              style: TextStyle(
                color: isUser ? Colors.white : AppColors.text,
                fontSize: 13.5,
                height: 1.4,
                fontWeight: isUser ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _bubbleTimestamp(msg.createdAt),
            textAlign: isUser ? TextAlign.right : TextAlign.left,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          if (msg.sourceLabel != null) ...[
            const SizedBox(height: 2),
            Text(
              '${msg.sourceLabel}${msg.sourceDate != null ? ' • ${msg.sourceDate}' : ''}',
              textAlign: isUser ? TextAlign.right : TextAlign.left,
              style: const TextStyle(color: AppColors.muted, fontSize: 10.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator({required this.label});

  final String label;

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
              border: Border.all(
                color: AppColors.border.withValues(alpha: 0.9),
              ),
              boxShadow: AppShadows.level1For(Brightness.light),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final phase =
                          ((_controller.value + i * 0.2) % 1.0) * 2 * math.pi;
                      return Padding(
                        padding: EdgeInsets.only(right: i == 2 ? 0 : 5),
                        child: Opacity(
                          opacity: 0.35 + 0.65 * math.sin(phase),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.brand,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                const SizedBox(width: 9),
                Text(
                  widget.label,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCaption extends StatelessWidget {
  const _SectionCaption({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12.5,
                color: AppColors.slate,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
      child: Divider(height: 1, thickness: 1, color: AppColors.border),
    );
  }
}

class _TwoColRow extends StatelessWidget {
  const _TwoColRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final bg = highlight
        ? AppColors.orange.withValues(alpha: 0.08)
        : Colors.transparent;
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (highlight) ...[
            const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.orange,
              size: 15,
            ),
            const SizedBox(width: 4),
          ],
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: highlight ? AppColors.orange : AppColors.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({
    required this.action,
    required this.onConfirm,
    required this.onCancel,
    this.onEditLabDate,
    this.onEditLabHb,
    this.onEditLabReportType,
    this.onEditMedicineTime,
  });

  final CareChatPendingAction action;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final ValueChanged<DateTime>? onEditLabDate;
  final ValueChanged<double>? onEditLabHb;
  final ValueChanged<String>? onEditLabReportType;
  final void Function(String time, {int? weekday, int? removeWeekday})?
  onEditMedicineTime;

  @override
  Widget build(BuildContext context) {
    final confirmLabel = action.metadata['versionMode'] == 'newerVersion'
        ? 'Save As New Version'
        : 'Confirm & Save';
    final maxHeight = MediaQuery.sizeOf(context).height * 0.56;
    return CustomCard(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.fact_check_rounded, color: AppColors.teal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      action.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (action.metadata['versionMode'] == 'newerVersion') ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandSoft.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: const Text(
                    'Similar report exists. Add as new corrected version? Existing values are kept.',
                    style: TextStyle(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (action.medicineDraft != null)
                CareChatMedicinePreview(
                  action: action,
                  onEditTime: onEditMedicineTime,
                )
              else if (action.labDraft != null)
                CareChatLabPreview(
                  action: action,
                  onEditDate: onEditLabDate,
                  onEditHb: onEditLabHb,
                  onEditReportType: onEditLabReportType,
                )
              else
                ...action.summaryLines.map(
                  (line) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(line, style: const TextStyle(fontSize: 13)),
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onCancel,
                      child: const Text('Cancel'),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () async {
                        final draft = action.labDraft;
                        if (draft != null && onEditLabDate != null) {
                          final initial = draft.date.year < 2000
                              ? DateTime.now()
                              : draft.date;
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: initial,
                            firstDate: DateTime(2000),
                            lastDate: DateTime.now().add(
                              const Duration(days: 1),
                            ),
                          );
                          if (picked != null) onEditLabDate!(picked);
                        }
                      },
                      child: const Text('Edit'),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      onPressed: onConfirm,
                      child: Text(confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CareChatMedicinePreview extends StatelessWidget {
  const CareChatMedicinePreview({
    required this.action,
    required this.onEditTime,
    super.key,
  });

  final CareChatPendingAction action;
  final void Function(String time, {int? weekday, int? removeWeekday})?
  onEditTime;

  @override
  Widget build(BuildContext context) {
    final draft = action.medicineDraft!;
    final isUpdate = draft.existingId != null;
    final freq = draft.frequency;
    final changeLines = action.summaryLines
        .where((l) => l.contains('→'))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        const _SectionCaption(label: 'Medicine identity'),
        _TwoColRow(label: 'Name', value: draft.name),
        _TwoColRow(label: 'Strength', value: draft.dosage),
        _TwoColRow(label: 'Frequency', value: freq),
        const _SectionDivider(),
        const _SectionCaption(label: 'Schedule'),
        if (!draft.isCustomWeekly)
          _TwoColRow(
            label: 'Days',
            value: freq == 'As needed' ? 'As needed' : 'Daily',
          ),
        if (draft.isCustomWeekly) ...[
          for (final e in _groupByWeekday(draft.weeklySchedule))
            _TwoColRow(
              label: careChatWeekdayLabel(e.key),
              value: e.value.map(formatReminderTime).join(', '),
            ),
        ] else ...[
          _TwoColRow(
            label: 'Reminder Time(s)',
            value: draft.times.map(formatReminderTime).join(', '),
          ),
        ],
        const _TwoColRow(
          label: 'Notifications',
          value: 'Enabled (per app settings)',
        ),
        if (isUpdate && changeLines.isNotEmpty) ...[
          const _SectionDivider(),
          const _SectionCaption(label: 'Changes'),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 4),
            child: Text(
              changeLines.join('\n'),
              style: const TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: AppColors.slate,
                height: 1.35,
              ),
            ),
          ),
        ],
        if (onEditTime != null) ...[
          const _SectionDivider(),
          const _SectionCaption(label: 'Quick edits'),
          const SizedBox(height: 2),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.schedule_rounded, size: 16),
                label: const Text('Edit time'),
                backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                onPressed: () => _editTime(context),
              ),
              if (draft.isCustomWeekly)
                ActionChip(
                  avatar: const Icon(
                    Icons.calendar_view_week_rounded,
                    size: 16,
                  ),
                  label: const Text('Edit days'),
                  backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                  onPressed: () {},
                ),
              ActionChip(
                avatar: const Icon(Icons.repeat_rounded, size: 16),
                label: const Text('Edit frequency'),
                backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                onPressed: () {},
              ),
            ],
          ),
        ],
      ],
    );
  }

  List<MapEntry<int, List<String>>> _groupByWeekday(
    List<WeeklyReminderSlot> slots,
  ) {
    final map = <int, List<String>>{};
    for (final s in slots) {
      map.putIfAbsent(s.weekday, () => []).add(s.time);
    }
    final entries = map.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries;
  }

  Future<void> _editTime(BuildContext context) async {
    final ctrl = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit reminder time'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            hintText: 'Example: রাত ৯টা or 9 PM or 21:00',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (t == null || t.trim().isEmpty) return;
    onEditTime?.call(t.trim());
  }
}

class CareChatLabPreview extends StatelessWidget {
  const CareChatLabPreview({
    required this.action,
    required this.onEditDate,
    required this.onEditHb,
    required this.onEditReportType,
    super.key,
  });

  final CareChatPendingAction action;
  final ValueChanged<DateTime>? onEditDate;
  final ValueChanged<double>? onEditHb;
  final ValueChanged<String>? onEditReportType;

  @override
  Widget build(BuildContext context) {
    final draft = action.labDraft!;
    final uncertain = draft.uncertainFields;
    final rows = <_LabRow>[];
    if (draft.hemoglobin != null) {
      rows.add(
        _LabRow(
          'Hb',
          '${draft.hemoglobin!.toStringAsFixed(1)} g/dL',
          uncertain.contains('Hb'),
        ),
      );
    }
    if (draft.ferritin != null) {
      rows.add(
        _LabRow(
          'Ferritin',
          '${draft.ferritin!.toStringAsFixed(0)} ng/mL',
          uncertain.contains('Ferritin'),
        ),
      );
    }
    if (draft.wbc != null) {
      rows.add(
        _LabRow(
          'WBC',
          draft.wbc!.toStringAsFixed(1),
          uncertain.contains('WBC'),
        ),
      );
    }
    if (draft.platelets != null) {
      rows.add(
        _LabRow(
          'Platelets',
          draft.platelets!.toString(),
          uncertain.contains('Platelets'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 6),
        const _SectionCaption(label: 'Report identity'),
        Row(
          children: [
            Expanded(
              child: _TwoColRow(
                label: 'Report Type',
                value: draft.reportType ?? '(not detected)',
                highlight: uncertain.contains('Report Type'),
              ),
            ),
          ],
        ),
        _TwoColRow(
          label: 'Date',
          value: draft.date.year < 2000
              ? '(please select)'
              : isoDate(draft.date),
          highlight:
              uncertain.contains('Date') ||
              uncertain.contains('date') ||
              draft.date.year < 2000,
        ),
        if (uncertain.contains('Date') ||
            uncertain.contains('date') ||
            draft.date.year < 2000)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ActionChip(
              avatar: const Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: AppColors.orange,
              ),
              label: const Text('Date uncertain — tap to correct'),
              backgroundColor: AppColors.orange.withValues(alpha: 0.12),
              side: const BorderSide(color: AppColors.orange),
              onPressed: onEditDate == null
                  ? null
                  : () async {
                      final initial = draft.date.year < 2000
                          ? DateTime.now()
                          : draft.date;
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: initial,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) onEditDate!(picked);
                    },
            ),
          ),
        if (draft.candidateDates.length >= 2)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in draft.candidateDates)
                ActionChip(
                  label: Text(isoDate(d)),
                  onPressed: onEditDate == null ? null : () => onEditDate!(d),
                ),
            ],
          ),
        if (draft.patientId != null)
          _TwoColRow(
            label: 'Patient ID',
            value: draft.patientId!,
            highlight: uncertain.contains('Patient ID'),
          ),
        if (draft.patientName != null)
          _TwoColRow(
            label: 'Patient Name',
            value: draft.patientName!,
            highlight: uncertain.contains('Patient Name'),
          ),
        const _SectionDivider(),
        const _SectionCaption(label: 'Measured values'),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceWarm,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.8)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 4),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      if (r.uncertain) ...[
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: AppColors.orange,
                        ),
                        const SizedBox(width: 4),
                      ],
                      SizedBox(
                        width: 80,
                        child: Text(
                          r.test,
                          style: TextStyle(
                            color: r.uncertain
                                ? AppColors.orange
                                : AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          r.value,
                          style: TextStyle(
                            color: r.uncertain
                                ? AppColors.orange
                                : AppColors.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const _SectionDivider(),
        const _SectionCaption(label: 'Quick edits'),
        const SizedBox(height: 2),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onEditDate != null)
              ActionChip(
                avatar: const Icon(Icons.edit_calendar_rounded, size: 16),
                label: const Text('Edit report date'),
                backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                onPressed: () async {
                  final initial = draft.date.year < 2000
                      ? DateTime.now()
                      : draft.date;
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) onEditDate!(picked);
                },
              ),
            if (onEditHb != null)
              ActionChip(
                avatar: const Icon(Icons.bloodtype_rounded, size: 16),
                label: const Text('Edit Hb'),
                backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                onPressed: () => _editHb(context),
              ),
            if (onEditReportType != null)
              ActionChip(
                avatar: const Icon(Icons.edit_note_rounded, size: 16),
                label: const Text('Edit report type'),
                backgroundColor: AppColors.brandSoft.withValues(alpha: 0.5),
                onPressed: () => _editReportType(context),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _editHb(BuildContext context) async {
    final draft = action.labDraft!;
    final ctrl = TextEditingController(
      text: draft.hemoglobin?.toStringAsFixed(1) ?? '',
    );
    final val = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Hb value'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Hemoglobin (g/dL)',
            suffixText: 'g/dL',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (val == null) return;
    final hb = double.tryParse(val.trim());
    if (hb == null || hb <= 0) return;
    onEditHb?.call(hb);
  }

  Future<void> _editReportType(BuildContext context) async {
    const options = [
      'CBC',
      'CBC with ESR',
      'Ferritin Study',
      'Thyroid Function',
      'TSH',
      'Vitamin D',
      'Renal Function',
      'Other',
    ];
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Select report type'),
        children: options
            .map(
              (o) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, o),
                child: Text(o),
              ),
            )
            .toList(),
      ),
    );
    if (chosen == null || chosen.isEmpty) return;
    onEditReportType?.call(chosen);
  }
}

String isoDate(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

String _bubbleTimestamp(DateTime dt) {
  final now = DateTime.now();
  final sameDay =
      now.year == dt.year && now.month == dt.month && now.day == dt.day;
  final time = DateFormat('HH:mm').format(dt);
  if (sameDay) return time;
  return '${DateFormat.MMMd().format(dt)} $time';
}

class _LabRow {
  final String test;
  final String value;
  final bool uncertain;
  const _LabRow(this.test, this.value, this.uncertain);
}

class CareChatSuccessQuickActions extends StatelessWidget {
  const CareChatSuccessQuickActions({
    required this.msg,
    required this.onOpenMedicines,
    required this.onOpenReports,
    required this.onViewReminder,
    super.key,
  });

  final CareChatMessage msg;
  final VoidCallback onOpenMedicines;
  final VoidCallback onOpenReports;
  final VoidCallback onViewReminder;

  @override
  Widget build(BuildContext context) {
    final category = msg.metadata['category'];
    final isUpdate = msg.metadata['isUpdate'] == 'true';
    final chips = <Widget>[];
    if (category == 'medicine') {
      chips.add(
        _buildChip(
          context,
          label: 'Open Medicines',
          icon: Icons.medication_rounded,
          onTap: onOpenMedicines,
        ),
      );
      if (isUpdate) {
        chips.add(
          _buildChip(
            context,
            label: 'View Reminder',
            icon: Icons.notifications_active_rounded,
            onTap: onViewReminder,
          ),
        );
      }
    } else if (category == 'lab') {
      chips.add(
        _buildChip(
          context,
          label: 'Open Reports',
          icon: Icons.article_rounded,
          onTap: onOpenReports,
        ),
      );
    }
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 2),
      child: Wrap(spacing: 8, runSpacing: 8, children: chips),
    );
  }

  Widget _buildChip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: ActionChip(
        onPressed: onTap,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: AppColors.border.withValues(alpha: 0.9)),
        avatar: Icon(icon, size: 16, color: AppColors.brandDark),
        label: Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppColors.brandDeep,
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.onSend,
    required this.onAttachLab,
  });

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;
  final VoidCallback onAttachLab;

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom;
    final capsuleRadius = BorderRadius.circular(28);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 6, 12, bottomPad + 10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: capsuleRadius,
          boxShadow: AppShadows.level2For(Theme.of(context).brightness),
        ),
        child: ClipRRect(
          borderRadius: capsuleRadius,
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: capsuleRadius,
                border: Border.all(color: AppColors.border, width: 1.0),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.96),
                    const Color(0xFFF5FCF8).withValues(alpha: 0.92),
                  ],
                ),
              ),
              child: CustomPaint(
                foregroundPainter: LiquidGlassRimPainter(
                  borderRadius: capsuleRadius,
                  strokeWidth: 1.1,
                  topAlpha: 0.90,
                  midAlpha: 0.30,
                  bottomAlpha: 0.45,
                  tint: AppColors.mint,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        onPressed: busy ? null : onAttachLab,
                        icon: const Icon(Icons.attach_file_rounded),
                        color: AppColors.brandDeep,
                        tooltip: 'Upload report',
                      ),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: busy ? null : (_) => onSend(),
                          decoration: InputDecoration(
                            hintText:
                                'Ask about records or add a confirmed entry…',
                            filled: true,
                            fillColor: const Color(0xFFF3F8F5),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(20),
                              borderSide: BorderSide(
                                color: AppColors.brand.withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: busy ? null : onSend,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.brand,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(13),
                        ),
                        child: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
