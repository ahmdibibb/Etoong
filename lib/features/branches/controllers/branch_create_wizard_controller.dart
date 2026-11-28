import 'package:flutter/foundation.dart';

import '../../../models/branch.dart';
import '../../../services/branch_service.dart';
import '../../../utils/app_error_message.dart';
import '../../employees/models/team_member.dart';
import '../../regions/models/region.dart';

enum BranchWizardStatus { pending, running, succeeded, failed }

class BranchWizardStep {
  const BranchWizardStep(this.status, [this.message]);

  final BranchWizardStatus status;
  final String? message;
}

class BranchCreateWizardController extends ChangeNotifier {
  BranchCreateWizardController({
    required this.activeBranch,
    required List<Branch> initialBranches,
    required this.inventoryEnabled,
    required this.taxEnabled,
    required double taxRate,
    required Future<String> Function(BranchCreateWizardController) createBranch,
    required Future<List<Branch>> Function() loadBranches,
    required Future<CatalogCopyResult> Function(String, String) copyCatalog,
    required Future<List<TeamMember>> Function(String) loadTeam,
    required Future<void> Function({
      required String storeId,
      required String employeeId,
      required String? role,
      required List<String> branchIds,
    })
    updateAccess,
  }) : _initialIds = initialBranches.map((branch) => branch.id).toSet(),
       sources = List.unmodifiable(
         initialBranches.where(
           (branch) =>
               branch.organizationId == activeBranch.organizationId &&
               branch.isActive &&
               branch.role == 'owner',
         ),
       ),
       _createBranch = createBranch,
       _loadBranches = loadBranches,
       _copyCatalog = copyCatalog,
       _loadTeam = loadTeam,
       _updateAccess = updateAccess,
       _initialBusinessType =
           activeBranch.businessTypeCode ?? activeBranch.businessType ?? '',
       businessType =
           activeBranch.businessTypeCode ?? activeBranch.businessType ?? '',
       _initialInventoryEnabled = inventoryEnabled,
       _initialTaxEnabled = taxEnabled,
       _initialTaxRate = taxRate,
       taxRateText = _formatTaxRate(taxRate);

  final Branch activeBranch;
  final Set<String> _initialIds;
  final List<Branch> sources;
  final Future<String> Function(BranchCreateWizardController) _createBranch;
  final Future<List<Branch>> Function() _loadBranches;
  final Future<CatalogCopyResult> Function(String, String) _copyCatalog;
  final Future<List<TeamMember>> Function(String) _loadTeam;
  final Future<void> Function({
    required String storeId,
    required String employeeId,
    required String? role,
    required List<String> branchIds,
  })
  _updateAccess;

  final String _initialBusinessType;
  bool _initialInventoryEnabled;
  bool _initialTaxEnabled;
  double _initialTaxRate;

  String name = '';
  String address = '';
  String phone = '';
  String businessType;
  Province? province;
  Regency? city;
  bool inventoryEnabled;
  bool taxEnabled;
  String taxRateText;
  bool? _copyChoice;
  String? _catalogSourceId;
  final _selectedEmployees = <String, TeamMember>{};

  final _employeeSteps = <String, BranchWizardStep>{};
  BranchWizardStep create = const BranchWizardStep(BranchWizardStatus.pending);
  BranchWizardStep catalog = const BranchWizardStep(BranchWizardStatus.pending);
  CatalogCopyResult? catalogResult;
  String? branchId;
  List<Branch> existingBranches = const [];
  String? recoveryError;
  bool busy = false;
  bool _disposed = false;

  Iterable<TeamMember> get selectedEmployees => _selectedEmployees.values;
  Map<String, BranchWizardStep> get employeeSteps =>
      Map.unmodifiable(_employeeSteps);
  bool isEmployeeSelected(TeamMember member) =>
      _selectedEmployees.containsKey(member.employeeId);

  bool get copyProducts =>
      _copyChoice ??
      (businessType == _initialBusinessType &&
          sources.any((branch) => branch.id == activeBranch.id));
  String? get catalogSourceId =>
      _catalogSourceId ??
      (sources.any((branch) => branch.id == activeBranch.id)
          ? activeBranch.id
          : sources.firstOrNull?.id);
  double? get enteredTaxRate {
    final text = taxRateText.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(text)) return null;
    final rate = double.parse(text);
    return rate <= 100 ? rate : null;
  }

  double get taxRate => enteredTaxRate ?? _initialTaxRate;
  bool get infoValid => name.trim().isNotEmpty && businessType.isNotEmpty;
  bool get settingsValid =>
      (!taxEnabled || enteredTaxRate != null) &&
      (!copyProducts || catalogSourceId != null);
  bool get hasEdits =>
      name.isNotEmpty ||
      address.isNotEmpty ||
      phone.isNotEmpty ||
      businessType != _initialBusinessType ||
      province != null ||
      inventoryEnabled != _initialInventoryEnabled ||
      taxEnabled != _initialTaxEnabled ||
      enteredTaxRate != _initialTaxRate ||
      _copyChoice != null ||
      _catalogSourceId != null ||
      _selectedEmployees.isNotEmpty;

  void inheritSettings({
    required bool inventory,
    required bool tax,
    required double rate,
  }) {
    inventoryEnabled = _initialInventoryEnabled = inventory;
    taxEnabled = _initialTaxEnabled = tax;
    _initialTaxRate = rate;
    taxRateText = _formatTaxRate(rate);
  }

  void chooseProvince(Province? next) {
    if (province?.code != next?.code) city = null;
    province = next;
    _notify();
  }

  void chooseCopy(bool copy) {
    _copyChoice = copy;
    _notify();
  }

  void chooseCatalogSource(String id) {
    _catalogSourceId = id;
    _notify();
  }

  static bool canSelectEmployee(TeamMember member) =>
      member.isInternal &&
      member.isActive &&
      member.role != 'owner' &&
      member.employeeId != null;

  void selectEmployee(TeamMember member, bool selected) {
    if (busy || !canSelectEmployee(member)) return;
    final id = member.employeeId!;
    if (selected) {
      _selectedEmployees[id] = member;
    } else {
      _selectedEmployees.remove(id);
    }
    _notify();
  }

  Future<void> submit() async {
    if (busy ||
        create.status != BranchWizardStatus.pending ||
        !infoValid ||
        !settingsValid) {
      return;
    }
    for (final id in _selectedEmployees.keys) {
      _employeeSteps[id] = const BranchWizardStep(BranchWizardStatus.pending);
    }
    await _run(_create);
  }

  Future<void> retryCreate() async {
    if (busy ||
        create.status != BranchWizardStatus.failed ||
        existingBranches.isNotEmpty) {
      return;
    }
    await _run(() async {
      if (await _checkForCreatedBranch()) await _create();
    });
  }

  Future<void> useExistingBranch(String id) async {
    if (busy || !existingBranches.any((branch) => branch.id == id)) return;
    await _run(() => _completeCreate(id));
  }

  Future<void> retryCatalog() async {
    if (busy || catalog.status != BranchWizardStatus.failed) return;
    await _run(_copy);
  }

  Future<void> retryEmployee(String id) async {
    if (busy || _employeeSteps[id]?.status != BranchWizardStatus.failed) return;
    await _run(() => _assign(id));
  }

  Future<void> _create() async {
    create = const BranchWizardStep(BranchWizardStatus.running);
    _notify();
    final String id;
    try {
      id = await _createBranch(this);
    } catch (error) {
      create = BranchWizardStep(
        BranchWizardStatus.failed,
        branchWizardErrorMessage(error),
      );
      _notify();
      await _checkForCreatedBranch();
      return;
    }
    await _completeCreate(id);
  }

  Future<bool> _checkForCreatedBranch() async {
    recoveryError = null;
    _notify();
    try {
      final current = await _loadBranches();
      final expected = name.trim().toLowerCase();
      existingBranches = current
          .where(
            (branch) =>
                branch.organizationId == activeBranch.organizationId &&
                branch.isActive &&
                branch.role == 'owner' &&
                !_initialIds.contains(branch.id) &&
                branch.name.trim().toLowerCase() == expected,
          )
          .toList(growable: false);
      return !_disposed && existingBranches.isEmpty;
    } catch (error) {
      recoveryError = branchWizardErrorMessage(error);
      return false;
    }
  }

  Future<void> _completeCreate(String id) async {
    branchId = id;
    existingBranches = const [];
    create = const BranchWizardStep(BranchWizardStatus.succeeded);
    _notify();
    if (_disposed) return;
    if (copyProducts) await _copy();
    for (final id in _selectedEmployees.keys) {
      if (_disposed) return;
      await _assign(id);
    }
  }

  Future<void> _copy() async {
    catalog = const BranchWizardStep(BranchWizardStatus.running);
    _notify();
    try {
      catalogResult = await _copyCatalog(catalogSourceId!, branchId!);
      catalog = const BranchWizardStep(BranchWizardStatus.succeeded);
    } catch (error) {
      catalog = BranchWizardStep(
        BranchWizardStatus.failed,
        branchWizardErrorMessage(error),
      );
    }
    _notify();
  }

  Future<void> _assign(String id) async {
    _employeeSteps[id] = const BranchWizardStep(BranchWizardStatus.running);
    _notify();
    try {
      // K25: daftar akhir harus memakai akses terbaru, termasuk saat mencoba ulang.
      final team = await _loadTeam(activeBranch.id);
      if (_disposed) return;
      final member = team
          .where((member) => member.employeeId == id)
          .firstOrNull;
      if (member == null || !canSelectEmployee(member)) {
        _employeeSteps[id] = const BranchWizardStep(
          BranchWizardStatus.failed,
          'Karyawan aktif tidak ditemukan.',
        );
      } else {
        final home = member.homeStoreId?.trim();
        final storeId = home == null || home.isEmpty ? activeBranch.id : home;
        await _updateAccess(
          storeId: storeId,
          employeeId: id,
          role: null,
          branchIds: {...member.branchIds, branchId!}.toList(),
        );
        _employeeSteps[id] = const BranchWizardStep(
          BranchWizardStatus.succeeded,
        );
      }
    } catch (error) {
      _employeeSteps[id] = BranchWizardStep(
        BranchWizardStatus.failed,
        errorCode(error) == '42501'
            ? 'Penugasan ditolak. Periksa izin Anda.'
            : branchWizardErrorMessage(error),
      );
    }
    _notify();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_disposed) return;
    busy = true;
    try {
      await action();
    } finally {
      busy = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String _formatTaxRate(double rate) =>
    rate == rate.truncateToDouble() ? rate.toStringAsFixed(0) : rate.toString();
