import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';
import '../widgets/materials/material_sheets.dart';
import '../widgets/task_material_workflow.dart' show ReceiptPreviewDialog;
import 'order_detail_screen.dart';

/// Site Materials & Procurement tab: place material orders, track clear
/// lifecycle stages, upload delivery invoices, and contact vendors.
class MaterialRequestsScreen extends ConsumerStatefulWidget {
  final String projectId;

  const MaterialRequestsScreen({super.key, required this.projectId});

  @override
  ConsumerState<MaterialRequestsScreen> createState() =>
      _MaterialRequestsScreenState();
}

class _MaterialRequestsScreenState extends ConsumerState<MaterialRequestsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<Map<String, dynamic>> _catalog = [];
  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _vendors = [];
  List<Map<String, dynamic>> _flats = [];

  bool _isLoading = true;
  String? _loadError;
  String _statusFilter = 'all';
  String? _updatingOrderId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    _fetchData();
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = _requests.isEmpty;
      _loadError = null;
    });

    List<Map<String, dynamic>> toList(dynamic raw) {
      if (raw is! List) return [];
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    try {
      final res = await Future.wait([
        apiClient.get('/materials/catalog'),
        apiClient.get('/materials/requests?projectId=${widget.projectId}'),
        apiClient.get('/materials/vendors'),
        apiClient.get('/flats?projectId=${widget.projectId}'),
      ]);

      if (!mounted) return;
      setState(() {
        _catalog = toList(res[0].data);
        _requests = toList(res[1].data);
        _vendors = toList(res[2].data);
        _flats = toList(res[3].data);
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = extractErrorMessage(e);
        });
      }
    }
  }

  void _mergeUpdatedOrder(Map<String, dynamic> updated) {
    final updatedId = (updated['id'] ?? updated['_id'] ?? '').toString();
    if (updatedId.isEmpty) {
      _fetchData();
      return;
    }
    setState(() {
      _requests = _requests
          .map(
            (r) => (r['id'] ?? r['_id'] ?? '').toString() == updatedId
                ? updated
                : r,
          )
          .toList();
    });
  }

  Future<void> _openStatusUpdater(Map<String, dynamic> req) async {
    if (isOrderStatusLocked(req)) return;
    final updated = await showOrderStatusPickerSheet(
      context: context,
      order: req,
    );
    if (updated != null && mounted) {
      _mergeUpdatedOrder(updated);
    }
  }

  Future<void> _markDeliveredWithInvoice(Map<String, dynamic> req) async {
    if (isOrderStatusLocked(req)) return;
    final updated = await showOrderDeliveryAndInvoiceSheet(
      context: context,
      order: req,
    );
    if (updated != null && mounted) {
      _mergeUpdatedOrder(updated);
    }
  }

  Future<void> _quickAdvanceStatus(
    Map<String, dynamic> req,
    String nextStatus,
  ) async {
    if (isOrderStatusLocked(req)) return;
    if (nextStatus == 'delivered') {
      await _markDeliveredWithInvoice(req);
      return;
    }

    final l = AppLocalizations.of(context)!;
    final orderId = (req['id'] ?? req['_id'] ?? '').toString();
    if (orderId.isEmpty || _updatingOrderId != null) return;

    setState(() => _updatingOrderId = orderId);
    try {
      final res = await apiClient.patch(
        '/materials/requests/$orderId/status',
        data: {'status': nextStatus},
      );
      final updated = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : <String, dynamic>{...req, 'status': nextStatus};
      if (!mounted) return;
      _mergeUpdatedOrder(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l.orderStatusUpdatedMsg(orderStatusLabel(l, nextStatus)),
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => _updatingOrderId = null);
    }
  }

  void _openOrderDetail(Map<String, dynamic> req, bool isAdmin, bool canEdit) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => OrderDetailScreen(
          order: req,
          isAdmin: isAdmin,
          canEdit: canEdit,
          onUpdated: (updated) {
            if (mounted) {
              _mergeUpdatedOrder(updated);
            }
          },
        ),
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(authProvider).currentUser;
    final canEdit = user?.role.canEdit ?? false;
    final isAdmin = user?.role.isAdmin ?? false;
    final isWide = MediaQuery.sizeOf(context).width >= 640;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l.materialsTitle),
        actions: [
          if (canEdit && isWide) ...[
            FilledButton.icon(
              onPressed: () {
                if (_tabController.index == 1) {
                  showAddVendorSheet(context: context, onSaved: _fetchData);
                } else {
                  showRequestMaterialSheet(
                    context: context,
                    projectId: widget.projectId,
                    catalog: _catalog,
                    vendors: _vendors,
                    flats: _flats,
                    onSaved: _fetchData,
                  );
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                _tabController.index == 1
                    ? l.addVendorBtn
                    : l.requestMaterialBtn,
              ),
            ),
            const SizedBox(width: 8),
          ],
          IconButton(
            tooltip: l.refresh,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l.ordersTab),
            Tab(text: l.vendorsTab),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null && _requests.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.connectionError,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(_loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _fetchData, child: Text(l.retry)),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOrdersTab(l, cs, canEdit, isAdmin, isWide),
                    _buildVendorsTab(l, cs, canEdit, isWide),
                  ],
                ),
              ),
            ),
      floatingActionButton: (canEdit && !isWide)
          ? FloatingActionButton.extended(
              onPressed: () {
                if (_tabController.index == 1) {
                  showAddVendorSheet(context: context, onSaved: _fetchData);
                } else {
                  showRequestMaterialSheet(
                    context: context,
                    projectId: widget.projectId,
                    catalog: _catalog,
                    vendors: _vendors,
                    flats: _flats,
                    onSaved: _fetchData,
                  );
                }
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(
                _tabController.index == 1
                    ? l.addVendorBtn
                    : l.requestMaterialBtn,
              ),
            )
          : null,
    );
  }

  Widget _buildOrdersTab(
    AppLocalizations l,
    ColorScheme cs,
    bool canEdit,
    bool isAdmin,
    bool isWide,
  ) {
    final filtered = _requests.where((req) {
      if (_statusFilter == 'all') return true;
      return normalizedOrderStatus(req) == _statusFilter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchData,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 14, 16, isWide ? 24 : 96),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children:
                  [
                    ('all', l.filterAllCount(_requests.length)),
                    ...kOrderStatusOptions.map(
                      (s) => (s, orderStatusLabel(l, s)),
                    ),
                  ].map((pair) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(pair.$2),
                        selected: _statusFilter == pair.$1,
                        onSelected: (sel) {
                          if (sel) setState(() => _statusFilter = pair.$1);
                        },
                      ),
                    );
                  }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          if (_requests.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 64),
              child: Center(
                child: Text(
                  l.noOrdersYet,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: AppTheme.cardDecoration(context),
              child: Text(
                l.noMatchingOrders,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            )
          else
            ...filtered.map(
              (req) => _buildOrderCard(req, l, cs, canEdit, isAdmin),
            ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    Map<String, dynamic> req,
    AppLocalizations l,
    ColorScheme cs,
    bool canEdit,
    bool isAdmin,
  ) {
    final orderId = (req['id'] ?? req['_id'] ?? '').toString();
    final status = normalizedOrderStatus(req);
    final receiptUrl = orderReceiptUrl(req);
    final hasInvoice = receiptUrl.isNotEmpty;
    final isLocked = isOrderStatusLocked(req);
    final isUpdating = _updatingOrderId == orderId;

    final itemName = (req['item_name'] ?? '').toString();
    final qty = req['quantity'] ?? 0;
    final unit = (req['unit'] ?? '').toString();
    final poNumber = (req['po_number'] ?? '').toString();
    final vendorName = (req['vendor']?['name'] ?? req['vendor_name'] ?? '')
        .toString();
    final canModify = (canEdit || isAdmin) && !isLocked;

    final (nextStatus, nextLabel) = switch (status) {
      'pending' => ('approved', l.approveAndPoBtn),
      'approved' => ('ordered', l.markOrderedBtn),
      'ordered' => ('delivered', l.receiveDeliveryBtn),
      _ => (null, null),
    };

    final metaParts = <String>[
      if (poNumber.isNotEmpty) poNumber,
      if (vendorName.isNotEmpty) vendorName,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        onTap: () => _openOrderDetail(req, isAdmin, canEdit),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$itemName · $qty $unit',
                          style: AppTheme.tabular(
                            const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (metaParts.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            metaParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabular(
                              TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OrderStatusBadge(status: status, locked: isLocked),
                ],
              ),
              const SizedBox(height: 12),
              OrderStatusTimeline(status: status),
              const SizedBox(height: 12),
              if (isLocked)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.statusSuccess(
                          context,
                        ).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.statusSuccess(
                            context,
                          ).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: AppTheme.statusSuccess(context),
                          ),
                          const SizedBox(width: 5),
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
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => ReceiptPreviewDialog(request: req),
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 17),
                      label: Text(l.viewInvoiceBtn),
                    ),
                  ],
                )
              else if (canModify)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (status == 'delivered' && !hasInvoice)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: isUpdating
                            ? null
                            : () => _markDeliveredWithInvoice(req),
                        icon: const Icon(Icons.upload_file_outlined, size: 17),
                        label: Text(l.invoiceMissingLabel),
                      )
                    else if (nextStatus != null && nextLabel != null)
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: isUpdating
                            ? null
                            : () => _quickAdvanceStatus(req, nextStatus),
                        child: isUpdating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(nextLabel),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: isUpdating
                          ? null
                          : () => _openStatusUpdater(req),
                      icon: const Icon(Icons.sync_alt_rounded, size: 17),
                      label: Text(l.updateStatusBtn),
                    ),
                    if (hasInvoice)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 42),
                        ),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => ReceiptPreviewDialog(request: req),
                        ),
                        icon: const Icon(Icons.receipt_long_outlined, size: 17),
                        label: Text(l.viewInvoiceBtn),
                      ),
                  ],
                )
              else if (hasInvoice)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                  ),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => ReceiptPreviewDialog(request: req),
                  ),
                  icon: const Icon(Icons.receipt_long_outlined, size: 17),
                  label: Text(l.viewInvoiceBtn),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildVendorsTab(
    AppLocalizations l,
    ColorScheme cs,
    bool canEdit,
    bool isWide,
  ) {
    return RefreshIndicator(
      onRefresh: _fetchData,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, isWide ? 24 : 96),
        children: [
          if (canEdit)
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                onPressed: () =>
                    showAddVendorSheet(context: context, onSaved: _fetchData),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l.addVendorBtn),
              ),
            ),
          const SizedBox(height: 10),
          if (_vendors.isEmpty)
            AppCard(
              padding: const EdgeInsets.all(20),
              radius: 10,
              child: Text(
                l.noVendorsYet,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final twoCols = constraints.maxWidth >= 780;
                final cardWidth = twoCols
                    ? (constraints.maxWidth - 12) / 2
                    : constraints.maxWidth;

                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _vendors.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final v = entry.value;
                    final name = (v['name'] ?? '').toString();
                    final category = (v['category'] ?? '').toString();
                    final phone = (v['phone'] ?? '').toString();

                    return SizedBox(
                      width: cardWidth,
                      child: StaggeredEntrance(
                        index: idx,
                        child: AppCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              if (category.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  category,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (phone.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 42),
                                      ),
                                      onPressed: () => _launchPhone(phone),
                                      icon: const Icon(
                                        Icons.call_outlined,
                                        size: 18,
                                      ),
                                      label: Text(l.callBtn),
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(0, 42),
                                      ),
                                      onPressed: () => _launchWhatsApp(phone),
                                      icon: const Icon(
                                        Icons.chat_outlined,
                                        size: 18,
                                      ),
                                      label: Text(l.whatsappBtn),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }
}
