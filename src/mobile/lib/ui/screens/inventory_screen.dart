import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/storage/picked_file_helper.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/inventory_models.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Team equipment and purchase record-keeping. All totals come from the API.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  List<InventoryItem> _items = const [];
  InventoryBudgetSummary? _summary;
  String? _teamId;
  String? _userId;
  InventoryStatus? _filter;
  int _generation = 0;
  bool _loading = true;
  bool _creating = false;
  String? _error;
  final Set<String> _updatingStatusIds = <String>{};
  final Set<String> _deletingIds = <String>{};

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    _sessionChanged();
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    final nextTeamId = widget.session.selectedTeam?.id;
    final nextUserId = widget.session.currentUser?.id;
    if (_teamId == nextTeamId && _userId == nextUserId) return;
    _teamId = nextTeamId;
    _userId = nextUserId;
    final generation = ++_generation;
    _items = const [];
    _summary = null;
    _error = null;
    _loading = nextTeamId != null;
    if (mounted) setState(() {});
    if (nextTeamId != null) unawaited(_load(nextTeamId, generation));
  }

  Future<void> _load(String teamId, int generation) async {
    try {
      final values = await Future.wait<Object>([
        widget.session.inventoryRepository.listItems(teamId, status: _filter),
        widget.session.inventoryRepository.getSummary(teamId),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = values[0] as List<InventoryItem>;
        _summary = values[1] as InventoryBudgetSummary;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Purchases could not be loaded. Try again.';
      });
    }
  }

  Future<void> _refresh() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(teamId, generation);
  }

  Future<void> _applyFilter(InventoryStatus? status) async {
    if (_filter == status) return;
    _filter = status;
    final teamId = _teamId;
    final generation = ++_generation;
    setState(() {
      _items = const [];
      _loading = teamId != null;
      _error = null;
    });
    if (teamId != null) await _load(teamId, generation);
  }

  Future<void> _createItem() async {
    final teamId = _teamId;
    if (teamId == null ||
        !widget.session.isCurrentUserTeamLeader ||
        _creating) {
      return;
    }
    setState(() => _creating = true);
    try {
      final created = await showDialog<InventoryItem>(
        context: context,
        builder: (_) => _InventoryEditorDialog(
          onSave: (details) => widget.session.inventoryRepository.createItem(
            teamId: teamId,
            details: details,
          ),
        ),
      );
      if (created == null || !mounted || teamId != _teamId) return;
      await _refresh();
      if (mounted) _message('Inventory item added.');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _changeStatus(InventoryItem item) async {
    if (_teamId != item.teamId || _updatingStatusIds.contains(item.id)) return;
    final status = await showDialog<InventoryStatus>(
      context: context,
      builder: (_) => _InventoryStatusDialog(current: item.status),
    );
    if (status == null ||
        !mounted ||
        _teamId != item.teamId ||
        _updatingStatusIds.contains(item.id)) {
      return;
    }
    setState(() => _updatingStatusIds.add(item.id));
    try {
      await widget.session.inventoryRepository.updateStatus(
        teamId: item.teamId,
        itemId: item.id,
        status: status,
      );
      if (!mounted || _teamId != item.teamId) return;
      await _refresh();
      if (mounted) _message('Procurement status updated.');
    } on ApiException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('Status could not be updated. Try again.');
    } finally {
      if (mounted) setState(() => _updatingStatusIds.remove(item.id));
    }
  }

  Future<void> _editItem(InventoryItem item) async {
    if (_teamId != item.teamId || !widget.session.isCurrentUserTeamLeader) {
      return;
    }
    final updated = await showDialog<InventoryItem>(
      context: context,
      builder: (_) => _InventoryEditorDialog(
        initial: item,
        onSave: (details) => widget.session.inventoryRepository.updateItem(
          teamId: item.teamId,
          itemId: item.id,
          changes: details,
        ),
      ),
    );
    if (updated == null || !mounted || _teamId != item.teamId) return;
    await _refresh();
    if (mounted) _message('Inventory item updated.');
  }

  Future<void> _deleteItem(InventoryItem item) async {
    if (_teamId != item.teamId ||
        !widget.session.isCurrentUserTeamLeader ||
        _deletingIds.contains(item.id)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete inventory item?'),
        content: Text(
          '“${item.name}” and its private attachments will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        _teamId != item.teamId ||
        _deletingIds.contains(item.id)) {
      return;
    }
    _deletingIds.add(item.id);
    try {
      await widget.session.inventoryRepository.deleteItem(
        teamId: item.teamId,
        itemId: item.id,
      );
      if (!mounted || _teamId != item.teamId) return;
      await _refresh();
      if (mounted) _message('Inventory item deleted.');
    } on ApiException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('The item could not be deleted. Try again.');
    } finally {
      _deletingIds.remove(item.id);
    }
  }

  void _openItem(InventoryItem item) {
    Navigator.of(context).push<void>(
      GtTheme.pageRoute<void>(
        builder: (_) => InventoryItemDetailScreen(
          session: widget.session,
          item: item,
          onUpdated: (updated) {
            if (!mounted || updated.teamId != _teamId) return;
            unawaited(_refresh());
          },
          onDeleted: (itemId) {
            if (!mounted) return;
            setState(() {
              _items = _items
                  .where((value) => value.id != itemId)
                  .toList(growable: false);
            });
            unawaited(_refresh());
          },
        ),
      ),
    );
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.session.selectedTeam;
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(
        title: const Text('Purchases'),
        actions: [
          IconButton(
            key: const Key('inventory_refresh'),
            tooltip: 'Refresh inventory',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (widget.session.isCurrentUserTeamLeader)
            IconButton(
              key: const Key('inventory_create'),
              tooltip: 'Add item',
              onPressed: _creating ? null : _createItem,
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.inventory),
          ),
          _teamId == null
              ? const _InventoryNotice(
                  icon: Icons.groups_outlined,
                  title: 'Choose a team',
                  message: 'Team purchases appear here when you have an active team.',
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    key: const Key('inventory_list'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                    children: [
                      _InventorySummaryCard(
                        teamName: team?.name ?? 'Team workspace',
                        summary: _summary,
                      ),
                      const SizedBox(height: 14),
                      _InventoryFilters(
                        selected: _filter,
                        onSelected: (value) => unawaited(_applyFilter(value)),
                      ),
                      const SizedBox(height: 14),
                      if (_loading && _items.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: GtLoadingState(message: 'Loading purchases…'),
                        )
                      else if (_error != null && _items.isEmpty)
                        _InventoryNotice(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load inventory',
                          message: _error!,
                          actionLabel: 'Try again',
                          onAction: _refresh,
                        )
                      else if (_items.isEmpty)
                        _InventoryNotice(
                          icon: Icons.inventory_2_outlined,
                          artKind: GtEmptyArtKind.purchases,
                          title: _filter == null
                              ? 'No purchases recorded'
                              : 'No ${_inventoryStatusLabel(_filter!)} items',
                          message: _filter == null
                              ? (widget.session.isCurrentUserTeamLeader
                                    ? 'Add components and supplies as needed.'
                                    : 'Team purchases appear here once recorded.')
                              : 'No items match this procurement status.',
                          actionLabel:
                              widget.session.isCurrentUserTeamLeader &&
                                  _filter == null
                              ? 'Add first item'
                              : null,
                          onAction:
                              widget.session.isCurrentUserTeamLeader &&
                                  _filter == null
                              ? _createItem
                              : null,
                        )
                      else ...[
                        if (_error != null) ...[
                          _InventoryInlineError(
                            message: _error!,
                            onRetry: _refresh,
                          ),
                          const SizedBox(height: 10),
                        ],
                        for (final item in _items)
                          _InventoryItemCard(
                            item: item,
                            isLeader: widget.session.isCurrentUserTeamLeader,
                            onTap: () => _openItem(item),
                            onStatus: () => _changeStatus(item),
                            onEdit: () => _editItem(item),
                            onDelete: () => _deleteItem(item),
                          ),
                      ],
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}

class InventoryItemDetailScreen extends StatefulWidget {
  const InventoryItemDetailScreen({
    super.key,
    required this.session,
    required this.item,
    required this.onUpdated,
    required this.onDeleted,
  });

  final SessionController session;
  final InventoryItem item;
  final ValueChanged<InventoryItem> onUpdated;
  final ValueChanged<String> onDeleted;

  @override
  State<InventoryItemDetailScreen> createState() =>
      _InventoryItemDetailScreenState();
}

class _InventoryItemDetailScreenState extends State<InventoryItemDetailScreen> {
  late InventoryItem _item;
  List<InventoryAttachment> _attachments = const [];
  bool _loading = true;
  bool _uploading = false;
  bool _changingStatus = false;
  bool _deleting = false;
  final Set<String> _downloading = <String>{};
  int _generation = 0;
  String? _teamId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    widget.session.addListener(_teamChanged);
    _teamChanged();
  }

  @override
  void dispose() {
    widget.session.removeListener(_teamChanged);
    super.dispose();
  }

  bool get _authorizedView =>
      widget.session.selectedTeam?.id == _item.teamId &&
      widget.session.currentUser != null;

  bool get _leader => widget.session.isCurrentUserTeamLeader;

  void _teamChanged() {
    final nextTeamId = _authorizedView ? _item.teamId : null;
    if (_teamId == nextTeamId) return;
    _teamId = nextTeamId;
    final generation = ++_generation;
    _attachments = const [];
    _error = null;
    _loading = nextTeamId != null;
    if (mounted) setState(() {});
    if (nextTeamId != null) unawaited(_load(nextTeamId, generation));
  }

  Future<void> _load(String teamId, int generation) async {
    try {
      final values = await Future.wait<Object>([
        widget.session.inventoryRepository.getItem(
          teamId: teamId,
          itemId: _item.id,
        ),
        widget.session.inventoryRepository.listAttachments(
          teamId: teamId,
          itemId: _item.id,
        ),
      ]);
      if (!mounted || generation != _generation || !_authorizedView) return;
      setState(() {
        _item = values[0] as InventoryItem;
        _attachments = values[1] as List<InventoryAttachment>;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Item details could not be loaded. Try again.';
      });
    }
  }

  Future<void> _refresh() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(teamId, generation);
  }

  Future<void> _changeStatus() async {
    if (!_authorizedView || _changingStatus) return;
    final status = await showDialog<InventoryStatus>(
      context: context,
      builder: (_) => _InventoryStatusDialog(current: _item.status),
    );
    if (status == null || !mounted || !_authorizedView || _changingStatus) {
      return;
    }
    setState(() => _changingStatus = true);
    try {
      final updated = await widget.session.inventoryRepository.updateStatus(
        teamId: _item.teamId,
        itemId: _item.id,
        status: status,
      );
      if (!mounted || !_authorizedView) return;
      setState(() => _item = updated);
      widget.onUpdated(updated);
      _message('Procurement status updated.');
    } on ApiException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('Status could not be updated. Try again.');
    } finally {
      if (mounted) setState(() => _changingStatus = false);
    }
  }

  Future<void> _editItem() async {
    if (!_authorizedView || !_leader) return;
    final updated = await showDialog<InventoryItem>(
      context: context,
      builder: (_) => _InventoryEditorDialog(
        initial: _item,
        onSave: (details) => widget.session.inventoryRepository.updateItem(
          teamId: _item.teamId,
          itemId: _item.id,
          changes: details,
        ),
      ),
    );
    if (updated == null || !mounted || !_authorizedView) return;
    setState(() => _item = updated);
    widget.onUpdated(updated);
    _message('Inventory item updated.');
  }

  Future<void> _deleteItem() async {
    if (!_authorizedView || !_leader || _deleting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete inventory item?'),
        content: Text(
          '“${_item.name}” and its private attachments will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_authorizedView || _deleting) {
      return;
    }
    setState(() => _deleting = true);
    try {
      await widget.session.inventoryRepository.deleteItem(
        teamId: _item.teamId,
        itemId: _item.id,
      );
      if (!mounted || !_authorizedView) return;
      widget.onDeleted(_item.id);
      Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (mounted) _message(error.message);
    } catch (_) {
      if (mounted) _message('The item could not be deleted. Try again.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _uploadAttachment() async {
    if (!_authorizedView || _uploading) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final outcome = await PickedFileHelper.pickBoundedFile(
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      );
      if (!mounted || !_authorizedView) return;
      if (outcome.cancelled) return;
      if (outcome.pickerFailed) {
        setState(() => _error = 'Could not open the file picker. Try again.');
        return;
      }
      if (outcome.invalidType) {
        setState(() => _error = 'Choose a PDF, PNG or JPEG file.');
        return;
      }
      if (outcome.tooLarge) {
        setState(() => _error = 'File exceeds the 20 MiB upload limit.');
        return;
      }
      if (!outcome.hasFile) {
        setState(() => _error = 'Selected file is empty or unreadable.');
        return;
      }
      await widget.session.inventoryRepository.uploadAttachment(
        teamId: _item.teamId,
        itemId: _item.id,
        filename: outcome.filename!,
        bytes: outcome.bytes!,
        contentType: outcome.mediaType!,
      );
      if (!mounted || !_authorizedView) return;
      _message('Attachment uploaded.');
      await _refresh();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Attachment could not be uploaded.');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _downloadAttachment(InventoryAttachment attachment) async {
    if (!_authorizedView || _downloading.contains(attachment.id)) return;
    setState(() {
      _downloading.add(attachment.id);
      _error = null;
    });
    try {
      final bytes = await widget.session.inventoryRepository.downloadAttachment(
        teamId: _item.teamId,
        itemId: _item.id,
        attachmentId: attachment.id,
      );
      if (!mounted || !_authorizedView) return;
      if (bytes == null) {
        setState(() => _error = 'Attachment is no longer available.');
        return;
      }
      await showGtDownloadedFileDialog(
        context: context,
        filename: attachment.originalFilename,
        mediaType: attachment.mediaType,
        bytes: bytes,
        saveDialogTitle: 'Save attachment copy',
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Attachment could not be downloaded.');
      }
    } finally {
      if (mounted) setState(() => _downloading.remove(attachment.id));
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_authorizedView || _teamId == null) {
      return Scaffold(
        backgroundColor: GtColors.offWhite,
        appBar: AppBar(title: const Text('Purchase details')),
        body: const _InventoryNotice(
          icon: Icons.groups_outlined,
          title: 'Team changed',
          message: 'Go back and open an item from the selected team.',
        ),
      );
    }
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(
        title: const Text('Item details'),
        actions: [
          IconButton(
            tooltip: 'Refresh item',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (_leader)
            PopupMenuButton<String>(
              tooltip: 'Item options',
              onSelected: (value) {
                if (value == 'edit') unawaited(_editItem());
                if (value == 'delete') unawaited(_deleteItem());
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit item')),
                PopupMenuItem(value: 'delete', child: Text('Delete item')),
              ],
            ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.inventory),
          ),
          RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                _InventoryDetailCard(item: _item),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('inventory_update_status'),
                  onPressed: _changingStatus ? null : _changeStatus,
                  icon: _changingStatus
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.swap_horiz_rounded),
                  label: Text(
                    'Update status · ${_inventoryStatusLabel(_item.status)}',
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Receipts & photos',
                        style: GtTheme.display(
                          size: 17,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('inventory_upload_attachment'),
                      onPressed: _uploading ? null : _uploadAttachment,
                      icon: _uploading
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_file_rounded, size: 17),
                      label: Text(_uploading ? 'Uploading' : 'Add file'),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  _InventoryInlineError(message: _error!, onRetry: _refresh),
                  const SizedBox(height: 8),
                ],
                if (_loading && _attachments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: GtRingSpinner(
                        size: 26,
                        color: GtColors.burgundy,
                        strokeWidth: 3,
                      ),
                    ),
                  )
                else if (_attachments.isEmpty)
                  const _InventoryEmptyAttachments()
                else
                  for (final attachment in _attachments)
                    _AttachmentRow(
                      attachment: attachment,
                      downloading: _downloading.contains(attachment.id),
                      onDownload: () => _downloadAttachment(attachment),
                    ),
                const SizedBox(height: 8),
                Text(
                  'Files are private to current team members. Downloads use your signed-in account.',
                  style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryEditorDialog extends StatefulWidget {
  const _InventoryEditorDialog({required this.onSave, this.initial});

  final InventoryItem? initial;
  final Future<InventoryItem> Function(Map<String, Object?> details) onSave;

  @override
  State<_InventoryEditorDialog> createState() => _InventoryEditorDialogState();
}

class _InventoryEditorDialogState extends State<_InventoryEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _quantity;
  late final TextEditingController _unit;
  late final TextEditingController _supplier;
  late final TextEditingController _expected;
  late final TextEditingController _actual;
  late final TextEditingController _url;
  String? _purchaseDate;
  InventoryStatus _status = InventoryStatus.planned;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final item = widget.initial;
    _name = TextEditingController(text: item?.name ?? '');
    _description = TextEditingController(text: item?.description ?? '');
    _quantity = TextEditingController(text: item?.quantity ?? '1');
    _unit = TextEditingController(text: item?.unit ?? '');
    _supplier = TextEditingController(text: item?.supplier ?? '');
    _expected = TextEditingController(text: item?.expectedUnitCost ?? '');
    _actual = TextEditingController(text: item?.actualUnitCost ?? '');
    _url = TextEditingController(text: item?.productUrl ?? '');
    _purchaseDate = item?.purchaseDate;
    _status = item?.status ?? InventoryStatus.planned;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _quantity.dispose();
    _unit.dispose();
    _supplier.dispose();
    _expected.dispose();
    _actual.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = _purchaseDate == null
        ? now
        : DateTime.parse(_purchaseDate!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 25),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _purchaseDate = DateFormat('yyyy-MM-dd').format(picked));
    }
  }

  String? _validateQuantity(String? value) {
    final text = value?.trim() ?? '';
    if (!RegExp(r'^\d{1,9}(?:\.\d{1,3})?$').hasMatch(text)) {
      return 'Use a positive quantity (up to 3 decimals).';
    }
    if ((double.tryParse(text) ?? 0) <= 0) {
      return 'Quantity must be greater than zero.';
    }
    return null;
  }

  String? _validateMoney(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    if (!RegExp(r'^\d{1,10}(?:\.\d{1,2})?$').hasMatch(text)) {
      return 'Use a non-negative amount (up to 2 decimals).';
    }
    return null;
  }

  String? _validateUrl(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !{'https', 'http'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return 'Enter a valid http or https URL.';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final details = <String, Object?>{
      'name': _name.text.trim(),
      'description': _description.text.trim().isEmpty
          ? null
          : _description.text.trim(),
      'quantity': _quantity.text.trim(),
      'unit': _unit.text.trim().isEmpty ? null : _unit.text.trim(),
      'purchase_date': _purchaseDate,
      'supplier': _supplier.text.trim().isEmpty ? null : _supplier.text.trim(),
      'expected_unit_cost': _expected.text.trim().isEmpty
          ? null
          : _expected.text.trim(),
      'actual_unit_cost': _actual.text.trim().isEmpty
          ? null
          : _actual.text.trim(),
      'product_url': _url.text.trim().isEmpty ? null : _url.text.trim(),
    };
    if (!_editing) details['status'] = _status.name;
    try {
      final item = await widget.onSave(details);
      if (mounted) Navigator.of(context).pop(item);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Inventory item could not be saved.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _responsiveFields(List<Widget> fields) {
    final narrow = MediaQuery.sizeOf(context).width < 480;
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < fields.length; index++) ...[
            fields[index],
            if (index < fields.length - 1) const SizedBox(height: 6),
          ],
        ],
      );
    }
    return Row(
      children: [
        for (var index = 0; index < fields.length; index++) ...[
          Expanded(child: fields[index]),
          if (index < fields.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_editing ? 'Edit inventory item' : 'Add project purchase'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('inventory_name_input'),
                  controller: _name,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Item name'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an item name.'
                      : null,
                ),
                TextFormField(
                  key: const Key('inventory_description_input'),
                  controller: _description,
                  maxLength: 4000,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                ),
                _responsiveFields([
                  TextFormField(
                    key: const Key('inventory_quantity_input'),
                    controller: _quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Quantity'),
                    validator: _validateQuantity,
                  ),
                  TextFormField(
                    key: const Key('inventory_unit_input'),
                    controller: _unit,
                    maxLength: 32,
                    decoration: const InputDecoration(labelText: 'Unit'),
                  ),
                ]),
                const SizedBox(height: 6),
                _responsiveFields([
                  TextFormField(
                    key: const Key('inventory_expected_cost_input'),
                    controller: _expected,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Expected unit cost (EGP)',
                    ),
                    validator: _validateMoney,
                  ),
                  TextFormField(
                    key: const Key('inventory_actual_cost_input'),
                    controller: _actual,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Actual unit cost (EGP)',
                    ),
                    validator: _validateMoney,
                  ),
                ]),
                const SizedBox(height: 6),
                _responsiveFields([
                  OutlinedButton.icon(
                    key: const Key('inventory_purchase_date'),
                    onPressed: _saving ? null : _pickDate,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(
                      _purchaseDate == null
                          ? 'Purchase date'
                          : DateFormat('d MMM yyyy')
                                .format(DateTime.parse(_purchaseDate!)),
                    ),
                  ),
                  if (!_editing)
                    DropdownButtonFormField<InventoryStatus>(
                      key: const Key('inventory_status_input'),
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: [
                        for (final status in InventoryStatus.values)
                          DropdownMenuItem(
                            value: status,
                            child: Text(_inventoryStatusLabel(status)),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) => setState(
                              () => _status = value ?? InventoryStatus.planned,
                            ),
                    ),
                ]),
                TextFormField(
                  key: const Key('inventory_supplier_input'),
                  controller: _supplier,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Supplier (optional)',
                  ),
                ),
                TextFormField(
                  key: const Key('inventory_product_url_input'),
                  controller: _url,
                  maxLength: 2048,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Product link (optional)',
                  ),
                  validator: _validateUrl,
                ),
                if (_error != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: GtTheme.body(
                        size: 12,
                        color: GtColors.supportingRed,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('inventory_save_button'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_editing ? 'Save changes' : 'Save item'),
        ),
      ],
    );
  }
}

class _InventoryStatusDialog extends StatefulWidget {
  const _InventoryStatusDialog({required this.current});

  final InventoryStatus current;

  @override
  State<_InventoryStatusDialog> createState() => _InventoryStatusDialogState();
}

class _InventoryStatusDialogState extends State<_InventoryStatusDialog> {
  late InventoryStatus _selected = widget.current;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Procurement status'),
      content: RadioGroup<InventoryStatus>(
        groupValue: _selected,
        onChanged: (value) {
          if (value != null) setState(() => _selected = value);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final status in InventoryStatus.values)
              RadioListTile<InventoryStatus>(
                value: status,
                title: Text(_inventoryStatusLabel(status)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: const Text('Update status'),
        ),
      ],
    );
  }
}

class _InventorySummaryCard extends StatelessWidget {
  const _InventorySummaryCard({required this.teamName, required this.summary});

  final String teamName;
  final InventoryBudgetSummary? summary;

  @override
  Widget build(BuildContext context) {
    return GtFeatureCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            teamName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GtTheme.body(
              size: 12,
              weight: FontWeight.w600,
              color: GtColors.roseText,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Project purchase summary',
            style: GtTheme.display(
              size: 18,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SummaryAmount(
                  label: 'Expected budget',
                  amount: summary?.expectedTotalCost,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SummaryAmount(
                  label: 'Recorded spend',
                  amount: summary?.actualTotalCost,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${summary?.itemCount ?? 0} items · unit cost × quantity',
            style: GtTheme.body(size: 12, color: GtColors.roseText),
          ),
        ],
      ),
    );
  }
}

class _SummaryAmount extends StatelessWidget {
  const _SummaryAmount({required this.label, required this.amount});

  final String label;
  final String? amount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GtTheme.body(size: 12, color: GtColors.roseText)),
        const SizedBox(height: 2),
        Text(
          amount == null ? '—' : 'EGP ${_formatMoney(amount!)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GtTheme.display(
            size: 18,
            weight: FontWeight.w800,
            color: Colors.white,
            tabular: true,
          ),
        ),
      ],
    );
  }
}

class _InventoryFilters extends StatelessWidget {
  const _InventoryFilters({required this.selected, required this.onSelected});

  final InventoryStatus? selected;
  final ValueChanged<InventoryStatus?> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _FilterChip(
          key: const Key('inventory_filter_all'),
          label: 'All',
          selected: selected == null,
          onTap: () => onSelected(null),
        ),
        for (final status in InventoryStatus.values)
          _FilterChip(
            key: Key('inventory_filter_${status.name}'),
            label: _inventoryStatusLabel(status),
            selected: selected == status,
            onTap: () => onSelected(status),
          ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _InventoryItemCard extends StatelessWidget {
  const _InventoryItemCard({
    required this.item,
    required this.isLeader,
    required this.onTap,
    required this.onStatus,
    required this.onEdit,
    required this.onDelete,
  });

  final InventoryItem item;
  final bool isLeader;
  final VoidCallback onTap;
  final VoidCallback onStatus;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: GtColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
        side: const BorderSide(color: GtColors.cardBorder),
      ),
      child: InkWell(
        key: Key('inventory_item_${item.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: GtColors.softBlush,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.memory_rounded,
                  color: GtColors.burgundy,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 14, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.quantity}${item.unit == null || item.unit!.isEmpty ? '' : ' ${item.unit}'} · ${_inventoryStatusLabel(item.status)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                    if (item.expectedUnitCost != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Expected unit cost · EGP ${_formatMoney(item.expectedUnitCost!)}',
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w600,
                          color: GtColors.burgundy,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Inventory item actions',
                onSelected: (value) {
                  if (value == 'status') onStatus();
                  if (value == 'edit') onEdit();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'status',
                    child: Text('Update status'),
                  ),
                  if (isLeader) ...[
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit details'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete item'),
                    ),
                  ],
                ],
                icon: const Icon(Icons.more_vert_rounded, size: 20),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: GtColors.mutedInk,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InventoryDetailCard extends StatelessWidget {
  const _InventoryDetailCard({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final hasDescription = item.description?.trim().isNotEmpty == true;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusFeatureCard),
        border: const Border(
          left: BorderSide(color: GtColors.burgundy, width: 4),
        ),
        boxShadow: [
          BoxShadow(
            color: GtColors.ink.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.name,
                  style: GtTheme.display(size: 21, weight: FontWeight.w700),
                ),
              ),
              _InventoryStatusBadge(status: item.status),
            ],
          ),
          if (hasDescription) ...[
            const SizedBox(height: 8),
            Text(
              item.description!,
              style: GtTheme.body(
                size: 13,
                color: GtColors.mutedInk,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 16),
          _DetailLine(
            label: 'Quantity',
            value:
                '${item.quantity}${item.unit == null ? '' : ' ${item.unit}'}',
          ),
          if (item.purchaseDate != null)
            _DetailLine(
              label: 'Purchase date',
              value: DateFormat('d MMM yyyy')
                  .format(DateTime.parse(item.purchaseDate!)),
            ),
          if (item.supplier != null)
            _DetailLine(label: 'Supplier', value: item.supplier!),
          if (item.expectedUnitCost != null)
            _DetailLine(
              label: 'Expected unit cost',
              value: 'EGP ${_formatMoney(item.expectedUnitCost!)}',
            ),
          if (item.actualUnitCost != null)
            _DetailLine(
              label: 'Actual unit cost',
              value: 'EGP ${_formatMoney(item.actualUnitCost!)}',
            ),
          if (item.productUrl != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    item.productUrl!,
                    style: GtTheme.body(size: 12, color: GtColors.statusNavy),
                  ),
                ),
                IconButton(
                  key: const Key('inventory_copy_product_url'),
                  tooltip: 'Copy product link',
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: item.productUrl!),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Product link copied.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: GtTheme.body(size: 12, color: GtColors.mutedInk),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GtTheme.body(size: 12, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryStatusBadge extends StatelessWidget {
  const _InventoryStatusBadge({required this.status});

  final InventoryStatus status;

  @override
  Widget build(BuildContext context) {
    final used = status == InventoryStatus.used;
    final received = status == InventoryStatus.received;
    final color = used || received ? GtColors.burgundy : GtColors.statusNavy;
    final background = used || received
        ? GtColors.softBlush
        : GtColors.statusSoftBlue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
      ),
      child: Text(
        _inventoryStatusLabel(status),
        style: GtTheme.body(size: 11.5, weight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _AttachmentRow extends StatelessWidget {
  const _AttachmentRow({
    required this.attachment,
    required this.downloading,
    required this.onDownload,
  });

  final InventoryAttachment attachment;
  final bool downloading;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final isImage = attachment.mediaType.startsWith('image/');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: GtColors.softBlush,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              isImage ? Icons.image_outlined : Icons.receipt_long_outlined,
              size: 18,
              color: GtColors.burgundy,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.originalFilename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(size: 12.5, weight: FontWeight.w700),
                ),
                Text(
                  '${PickedFileHelper.formatByteSize(attachment.fileSizeBytes)} · ${DateFormat('d MMM yyyy').format(attachment.createdAt.toLocal())}',
                  style: GtTheme.body(size: 11.5, color: GtColors.mutedInk),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('inventory_attachment_download_${attachment.id}'),
            tooltip: 'Download attachment',
            onPressed: downloading ? null : onDownload,
            icon: downloading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}

class _InventoryNotice extends StatelessWidget {
  const _InventoryNotice({
    required this.icon,
    required this.title,
    required this.message,
    this.artKind,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final GtEmptyArtKind? artKind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (artKind != null)
              GtEmptyIllustration(kind: artKind!, size: 132)
            else
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: GtColors.softBlush,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: GtColors.burgundy),
              ),
            const SizedBox(height: 12),
            Text(
              title,
              style: GtTheme.display(size: 18, weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GtTheme.body(
                size: 13,
                color: GtColors.mutedInk,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InventoryInlineError extends StatelessWidget {
  const _InventoryInlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GtColors.errorBg,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: GtTheme.body(size: 12, color: GtColors.supportingRed),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _InventoryEmptyAttachments extends StatelessWidget {
  const _InventoryEmptyAttachments();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.warmSurface,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
      ),
      child: Row(
        children: [
          const Icon(Icons.attach_file_rounded, color: GtColors.mutedInk),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'No receipts or testing photos attached.',
              style: GtTheme.body(size: 12, color: GtColors.mutedInk),
            ),
          ),
        ],
      ),
    );
  }
}

String _inventoryStatusLabel(InventoryStatus status) => switch (status) {
  InventoryStatus.planned => 'Planned',
  InventoryStatus.ordered => 'Ordered',
  InventoryStatus.received => 'Received',
  InventoryStatus.used => 'In use',
};

String _formatMoney(String value) {
  final amount = num.tryParse(value);
  return amount == null ? value : amount.toStringAsFixed(2);
}
