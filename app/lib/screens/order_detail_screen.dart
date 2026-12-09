import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/task_material_workflow.dart'
    show TaskMaterialDeliverySheet, ReceiptPreviewDialog;

const List<String> kOrderLifecycleSteps = [
  'pending',
  'approved',
  'ordered',
  'delivered',
];

const List<String> kOrderStatusOptions = [
  'pending',
  'approved',
  'ordered',
  'delivered',
  'rejected',
];

String orderReceiptUrl(Map<String, dynamic> order) =>
    (order['receipt_url'] ?? '').toString().trim();

String normalizedOrderStatus(Map<String, dynamic> order) =>
    (order['status'] ?? 'pending').toString().toLowerCase().trim();

/// Orders marked `delivered` that have an uploaded supplier bill/invoice are
/// permanently finalized and cannot change status.
bool isOrderStatusLocked(Map<String, dynamic> order) =>
    normalizedOrderStatus(order) == 'delivered' &&
    orderReceiptUrl(order).isNotEmpty;

String orderStatusLabel(AppLocalizations l, String status) => switch (status) {
  'approved' => l.approvedStatus,
  'ordered' => l.orderedStatus,
  'delivered' => l.deliveredStatus,
  'rejected' => l.rejectedStatus,
  _ => l.pendingStatus,
};

(Color color, IconData icon) orderStatusVisuals(
  BuildContext context,
  String status,
) {
  final cs = Theme.of(context).colorScheme;
  return switch (status) {
    'approved' => (cs.primary, Icons.verified_outlined),
    'ordered' => (cs.primary, Icons.local_shipping_outlined),
    'delivered' => (
      AppTheme.statusSuccess(context),
      Icons.check_circle_outline_rounded,
    ),
    'rejected' => (AppTheme.statusDanger(context), Icons.cancel_outlined),
    _ => (AppTheme.statusWarning(context), Icons.schedule_rounded),
  };
}

/// Opens the delivery verification & invoice upload sheet for [order] and
/// returns the updated order record returned by the server (or null if dismissed).
Future<Map<String, dynamic>?> showOrderDeliveryAndInvoiceSheet({
  required BuildContext context,
  required Map<String, dynamic> order,
}) {
  if (isOrderStatusLocked(order)) return Future.value(null);
  return AppTheme.showAdaptiveSheet<Map<String, dynamic>>(
    context: context,
    maxWidth: 540,
    builder: (_) =>
        TaskMaterialDeliverySheet(request: order, onDelivered: () {}),
  );
}

/// Opens a visual status selector sheet for updating [order] status.
/// Selecting `delivered` automatically opens the delivery & invoice upload sheet.
Future<Map<String, dynamic>?> showOrderStatusPickerSheet({
  required BuildContext context,
  required Map<String, dynamic> order,
}) async {
  if (isOrderStatusLocked(order)) return null;
  final l = AppLocalizations.of(context)!;
  final currentStatus = normalizedOrderStatus(order);
  final orderId = (order['id'] ?? order['_id'] ?? '').toString();
  final itemName = (order['item_name'] ?? '').toString();
  final qty = order['quantity'] ?? 0;
  final unit = (order['unit'] ?? '').toString();

  final pickedStatus = await AppTheme.showAdaptiveSheet<String>(
    context: context,
    maxWidth: 480,
    builder: (sheetCtx) {
      final cs = Theme.of(sheetCtx).colorScheme;
      final theme = Theme.of(sheetCtx);
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.updateOrderStatusTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$itemName · $qty $unit',
                          style: AppTheme.tabular(
                            TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: l.cancel,
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...kOrderStatusOptions.map((status) {
                final selected = status == currentStatus;
                final (color, icon) = orderStatusVisuals(sheetCtx, status);
                final label = orderStatusLabel(l, status);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.pop(sheetCtx, status),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? color.withValues(alpha: 0.08)
                            : cs.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? color
                              : AppTheme.outlineColor(sheetCtx),
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(icon, size: 20, color: color),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: selected ? color : cs.onSurface,
                                  ),
                                ),
                                if (status == 'delivered')
                                  Text(
                                    l.invoiceRequiredToLockNote,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: color,
                            )
                          else
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: cs.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      );
    },
  );

  if (pickedStatus == null || !context.mounted) return null;
  if (pickedStatus == currentStatus) return null;

  if (pickedStatus == 'delivered') {
    return showOrderDeliveryAndInvoiceSheet(context: context, order: order);
  }

  try {
    final res = await apiClient.patch(
      '/materials/requests/$orderId/status',
      data: {'status': pickedStatus},
    );
    final updated = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : <String, dynamic>{...order, 'status': pickedStatus};
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l.orderStatusUpdatedMsg(orderStatusLabel(l, pickedStatus)),
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    }
    return updated;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
    }
    return null;
  }
}

/// High-contrast status badge with icon (and lock icon when finalized with invoice).
class OrderStatusBadge extends StatelessWidget {
  final String status;
  final bool locked;

  const OrderStatusBadge({
    super.key,
    required this.status,
    this.locked = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final (color, icon) = orderStatusVisuals(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            locked ? Icons.lock_outline_rounded : icon,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            orderStatusLabel(l, status),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Visual 4-step order lifecycle track (`Pending` -> `Approved` -> `Ordered` -> `Delivered`).
class OrderStatusTimeline extends StatelessWidget {
  final String status;
  final ValueChanged<String>? onStepTap;

  const OrderStatusTimeline({super.key, required this.status, this.onStepTap});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    if (status == 'rejected') {
      final danger = AppTheme.statusDanger(context);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: danger.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(Icons.cancel_outlined, size: 16, color: danger),
            const SizedBox(width: 6),
            Text(
              l.rejectedStatus,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: danger,
              ),
            ),
          ],
        ),
      );
    }

    final activeIdx = kOrderLifecycleSteps.indexOf(status);
    final resolvedIdx = activeIdx < 0 ? 0 : activeIdx;
    final activeColor = status == 'delivered'
        ? AppTheme.statusSuccess(context)
        : cs.primary;
    final inactiveColor = AppTheme.outlineColor(context);

    return Row(
      children: List.generate(kOrderLifecycleSteps.length, (idx) {
        final step = kOrderLifecycleSteps[idx];
        final isReached = idx <= resolvedIdx;
        final isCurrent = idx == resolvedIdx;
        final label = orderStatusLabel(l, step);

        Widget node = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (idx > 0)
                  Expanded(
                    child: Container(
                      height: 2.5,
                      color: idx <= resolvedIdx ? activeColor : inactiveColor,
                    ),
                  )
                else
                  const Expanded(child: SizedBox()),
                AnimatedContainer(
                  duration: AppMotion.resolve(context, AppMotion.standard),
                  curve: AppMotion.decelerate,
                  width: isCurrent ? 22 : 18,
                  height: isCurrent ? 22 : 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isReached ? activeColor : cs.surface,
                    border: Border.all(
                      color: isReached ? activeColor : inactiveColor,
                      width: 2,
                    ),
                  ),
                  child: isReached
                      ? Icon(
                          Icons.check_rounded,
                          size: isCurrent ? 13 : 11,
                          color: Colors.white,
                        )
                      : null,
                ),
                if (idx < kOrderLifecycleSteps.length - 1)
                  Expanded(
                    child: Container(
                      height: 2.5,
                      color: idx < resolvedIdx ? activeColor : inactiveColor,
                    ),
                  )
                else
                  const Expanded(child: SizedBox()),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                color: isReached ? cs.onSurface : cs.onSurfaceVariant,
              ),
            ),
          ],
        );

        if (onStepTap != null) {
          node = InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => onStepTap!(step),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: node,
            ),
          );
        }

        return Expanded(child: node);
      }),
    );
  }
}

/// Full-detail screen for a single material order with clear visual stage progression.
/// Once marked `delivered` with an uploaded invoice, status updates are locked.
class OrderDetailScreen extends StatefulWidget {
  final Map<String, dynamic> order;
  final bool isAdmin;
  final bool canEdit;
  final ValueChanged<Map<String, dynamic>>? onUpdated;

  const OrderDetailScreen({
    super.key,
    required this.order,
    required this.isAdmin,
    required this.canEdit,
    this.onUpdated,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late Map<String, dynamic> _order;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _order = Map<String, dynamic>.from(widget.order);
  }

  String get _status => normalizedOrderStatus(_order);
  String get _receiptUrl => orderReceiptUrl(_order);
  bool get _hasInvoice => _receiptUrl.isNotEmpty;
  bool get _isLocked => isOrderStatusLocked(_order);
  bool get _canModify => (widget.isAdmin || widget.canEdit) && !_isLocked;

  Future<void> _openDeliveryAndInvoiceSheet() async {
    if (_isLocked || _isUpdating) return;
    final updated = await showOrderDeliveryAndInvoiceSheet(
      context: context,
      order: _order,
    );
    if (updated != null && mounted) {
      setState(() => _order = updated);
      widget.onUpdated?.call(_order);
    }
  }

  Future<void> _applyStatus(String newStatus) async {
    final l = AppLocalizations.of(context)!;
    if (_isLocked || newStatus == _status || _isUpdating) return;

    if (newStatus == 'delivered') {
      await _openDeliveryAndInvoiceSheet();
      return;
    }

    setState(() => _isUpdating = true);
    try {
      final res = await apiClient.patch(
        '/materials/requests/${_order['id'] ?? _order['_id']}/status',
        data: {'status': newStatus},
      );
      final updated = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : {..._order, 'status': newStatus};
      if (!mounted) return;
      setState(() {
        _order = updated;
        _isUpdating = false;
      });
      widget.onUpdated?.call(_order);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l.orderStatusUpdatedMsg(orderStatusLabel(l, newStatus)),
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdating = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _launchPhone(String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isEmpty) return;
    await launchUrl(Uri.parse('tel:$cleaned'));
  }

  Future<void> _launchWhatsApp(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return;
    final formatted = digits.length == 10 ? '91$digits' : digits;
    await launchUrl(
      Uri.parse('https://wa.me/$formatted'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _sharePo() async {
    final poNumber = (_order['po_number'] ?? 'PO-${_order['id'] ?? ''}')
        .toString();
    final itemName = (_order['item_name'] ?? '').toString();
    final qty = _order['quantity'] ?? 0;
    final unit = (_order['unit'] ?? '').toString();
    final vendor = (_order['vendor']?['name'] ?? _order['vendor_name'] ?? '')
        .toString();
    final text =
        'Purchase Order $poNumber\nItem: $itemName ($qty $unit)${vendor.isNotEmpty ? '\nVendor: $vendor' : ''}';
    await SharePlus.instance.share(ShareParams(text: text, subject: poNumber));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;

    final itemName = (_order['item_name'] ?? '').toString();
    final qty = _order['quantity'] ?? 0;
    final unit = (_order['unit'] ?? '').toString();
    final category = (_order['category'] ?? '').toString();
    final notes = (_order['notes'] ?? '').toString();
    final poNumber = (_order['po_number'] ?? '').toString();
    final vendorName =
        (_order['vendor']?['name'] ?? _order['vendor_name'] ?? '').toString();
    final vendorPhone = (_order['vendor']?['phone'] ?? '').toString();
    final requestedBy = (_order['requestedBy']?['name'] ?? '').toString();
    final requiredBy = DateTime.tryParse(
      (_order['required_by'] ?? '').toString(),
    );

    return Scaffold(
      appBar: AppBar(title: Text(itemName.isEmpty ? l.ordersTab : itemName)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width >= 640 ? 24 : 16,
            ),
            children: [
              AppCard(
                padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$itemName · $qty $unit',
                        style: AppTheme.tabular(
                          (Theme.of(context).textTheme.titleMedium ??
                                  const TextStyle())
                              .copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OrderStatusBadge(status: _status, locked: _isLocked),
                  ],
                ),
                if (category.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    category,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ],
                if (poNumber.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    poNumber,
                    style: AppTheme.tabular(
                      TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
                if (requestedBy.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    requestedBy,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
                if (requiredBy != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('dd MMM yyyy').format(requiredBy.toLocal()),
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(notes),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.statusLabel,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (_hasInvoice)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 15,
                            color: AppTheme.statusSuccess(context),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l.invoiceUploadedLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.statusSuccess(context),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                OrderStatusTimeline(
                  status: _status,
                  onStepTap: _canModify ? _applyStatus : null,
                ),
                if (_isLocked) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.statusSuccess(
                        context,
                      ).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.statusSuccess(
                          context,
                        ).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: AppTheme.statusSuccess(context),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l.orderStatusLockedBanner,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.statusSuccess(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (widget.isAdmin || widget.canEdit) ...[
                  const SizedBox(height: 14),
                  if (_status == 'delivered' && !_hasInvoice) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.statusWarning(
                          context,
                        ).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.statusWarning(
                            context,
                          ).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.upload_file_outlined,
                            size: 18,
                            color: AppTheme.statusWarning(context),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              l.uploadInvoiceToLockHint,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _isUpdating
                            ? null
                            : _openDeliveryAndInvoiceSheet,
                        icon: const Icon(Icons.receipt_long_outlined, size: 18),
                        label: Text(l.invoiceMissingLabel),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    l.orderStatusStepHint,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: kOrderStatusOptions.map((option) {
                      final isSelected = option == _status;
                      final (color, icon) = orderStatusVisuals(context, option);
                      return ChoiceChip(
                        avatar: Icon(icon, size: 16, color: color),
                        label: Text(orderStatusLabel(l, option)),
                        selected: isSelected,
                        onSelected: _isUpdating
                            ? null
                            : (sel) {
                                if (sel && !isSelected) _applyStatus(option);
                              },
                      );
                    }).toList(),
                  ),
                ],
                if (_isUpdating) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (poNumber.isNotEmpty)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: _sharePo,
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: Text(l.sharePoBtn),
                ),
              if (_hasInvoice)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => ReceiptPreviewDialog(request: _order),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: Text(l.viewInvoiceBtn),
                ),
            ],
          ),
          if (vendorName.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              l.vendorsTab,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vendorName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (vendorPhone.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () => _launchPhone(vendorPhone),
                          icon: const Icon(Icons.call_outlined, size: 18),
                          label: Text(l.callBtn),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 42),
                          ),
                          onPressed: () => _launchWhatsApp(vendorPhone),
                          icon: const Icon(Icons.chat_outlined, size: 18),
                          label: Text(l.whatsappBtn),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
        ),
      ),
    );
  }
}
