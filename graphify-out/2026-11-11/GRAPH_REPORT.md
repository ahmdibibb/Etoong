# Graph Report - Etoong  (2026-11-11)

## Corpus Check
- cluster-only mode — file stats not available

## Summary
- 3219 nodes · 5062 edges · 163 communities (157 shown, 6 thin omitted)
- Extraction: 100% EXTRACTED · 0% INFERRED · 0% AMBIGUOUS
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `133cb911`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- Config App Theme
- Local App Database
- Local App Database G
- Providers Settings Provider
- Rekap Kas Screens
- Config Supabase Tables
- Screens Report Summary Cards
- Config App Router
- Attendance Screens
- Providers Rbac Provider
- Inventory Screens
- Screens Cart Screen
- Models Saved Order
- Branches Screens
- Providers Report Provider
- Cash Shift Models
- Config Permissions
- Models Stock Opname Session
- Saved Order Repository
- Screens Dashboard Screen
- Cash Shift Screens
- Providers Saved Order Provider
- Services Receipt Preview
- Screens Printer Settings Sheet
- Screens Tax Settings Screen
- Models Saved Order Sync
- Purchasing Screens
- Purchasing Screens
- Models Product
- Attendance Widgets
- Screens Dashboard Screen
- Services Branch Service
- Models Stock Opname Item
- Screens Product Form Screen
- Providers Register Provider
- Purchasing Providers
- Purchasing Screens
- Services Receipt Widgets
- Widgets App Drawer
- Purchasing Models
- Screens All Transactions Screen
- Purchasing Models
- Business Onboarding Providers
- Screens Report Expenses Section
- Models Transaction
- Providers Product Provider
- Services Stock Opname Service
- Providers Ticket Provider
- Providers Stock Opname Provider
- Services Report Pdf Service
- Screens Cart Screen
- Widgets App Nav Rail
- Cash Shift Screens
- Attendance Widgets
- Attendance Screens
- Business Onboarding Models
- Screens Custom Date Picker
- Config App Constants
- Providers Cart Provider
- Purchasing Repositories
- Stock Opname Screens
- Screens Tablet Weekly Sales
- Screens Cart Panel
- Providers Transaction Provider
- Utilities Date Format
- Providers Branch Provider
- Utilities Responsive
- Branches Widgets
- Screens Tablet Metrics Row
- Models Stock Movement
- Screens Saved Orders Sheet
- Providers Auth Provider
- Rekap Kas Models
- Services Saved Order Sync
- Business Onboarding Screens
- Rekap Kas Screens
- Stock Opname Screens
- Stock Opname Screens
- Models Store Member
- Screens Product List Screen
- Models Branch
- Screens Login Screen
- Screens Payment Methods Sheet
- Services Auth Service
- App
- Services Product Service
- Business Onboarding Screens
- Purchasing Models
- Stock Opname
- Screens Register Screen
- Screens Outlet Settings Sheet
- Attendance Models
- Attendance Screens
- Attendance Repositories
- Purchasing Screens
- Rekap Kas Repositories
- Models Transaction Item
- Screens Product Card
- Screens Settings Screen
- Screens Order Methods Sheet
- Screens Shipping Methods Sheet
- Services Transaction Service
- Models Register
- Config App Access
- Attendance Widgets
- Cash Shift Providers
- Cash Shift Repositories
- Rekap Kas Models
- Screens Setting Item Tile
- Screens Login Screen
- Utilities Adaptive Modal
- Screens Main Shell
- Screens Verify Email Screen
- Screens Auth Text Field
- Screens Report Date Filter
- Screens Report Screen
- Business Onboarding Services
- Providers Stock Opname Provider
- Screens Reset Password Screen
- Screens Report Screen
- Screens Receipt Display Settings
- Utilities Date Range
- Screens Auth Button
- Services Rbac Service
- Services Saved Order Sync
- Services Saved Order Remote
- Business Onboarding Providers
- Business Onboarding Screens
- Rekap Kas
- Widgets Hamburger Button
- Screens Pos Screen
- Rekap Kas Screens
- Rekap Kas Models
- Models Cart Item
- Attendance Models
- Attendance Providers
- Cash Shift Providers
- Purchasing Providers
- Models Profile
- Providers Cart Provider
- Screens Transaction Tile
- Config Supabase Config
- Business Onboarding Repositories
- Services Inventory Service
- Utilities Orientation
- Services Receipt Service
- Local App Database G
- Utilities App Logger
- Attendance Widgets
- Screens Setting Group Card
- Utilities Idempotency
- Attendance Screens
- Rekap Kas Screens
- Utilities Currency Formatter
- Config Feature Flags
- Rekap Kas Screens
- Local App Database
- Attendance Screens
- Screens Product Form Screen
- Screens Settings Screen
- Local App Database
- Rekap Kas Screens
- Providers Report Provider

## God Nodes (most connected - your core abstractions)
1. `authEpochProvider` - 52 edges
2. `settingsProvider` - 52 edges
3. `currentUserIdProvider` - 29 edges
4. `profileProvider` - 27 edges
5. `_` - 21 edges
6. `cartProvider` - 20 edges
7. `authNotifierProvider` - 17 edges
8. `_CartScreenState` - 16 edges
9. `productsProvider` - 15 edges
10. `attendanceRepositoryProvider` - 14 edges

## Surprising Connections (you probably didn't know these)
- `build` --references--> `settingsProvider`  [EXTRACTED]
  screens/settings/sheets/outlet_settings_sheet.dart → providers/settings_provider.dart
- `initState` --references--> `settingsProvider`  [EXTRACTED]
  screens/settings/sheets/outlet_settings_sheet.dart → providers/settings_provider.dart
- `initState` --references--> `settingsProvider`  [EXTRACTED]
  screens/settings/sheets/order_methods_sheet.dart → providers/settings_provider.dart
- `initState` --references--> `settingsProvider`  [EXTRACTED]
  screens/settings/sheets/shipping_methods_sheet.dart → providers/settings_provider.dart
- `build` --references--> `settingsProvider`  [EXTRACTED]
  screens/settings/receipt_display_settings_screen.dart → providers/settings_provider.dart

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Stock Opname Session Persistence Flow** — lib_features_stock_opname_readme_stock_opname_sessions, lib_features_stock_opname_readme_stock_opname_items, lib_features_stock_opname_readme_start_stock_opname_session, lib_features_stock_opname_readme_finalize_stock_opname [EXTRACTED 1.00]

## Communities (163 total, 6 thin omitted)

### Community 0 - "Config App Theme"
Cohesion: 0.03
Nodes (74): accent, accentContainer, accentLight, accentMuted, accentSurface, AppColors, AppTheme, background (+66 more)

### Community 1 - "Local App Database"
Cohesion: 0.03
Nodes (55): _alias, allTables, attachedDatabase, _clientSchemaVersionMeta, _createdAtMeta, _displayNameMeta, _itemsJsonMeta, _lastErrorMeta (+47 more)

### Community 2 - "Local App Database G"
Cohesion: 0.03
Nodes (70): _, actualTableName, _aggregateIdMeta, _aggregateTypeMeta, aliasedName, allSchemaEntities, copyWith, copyWithCompanion (+62 more)

### Community 3 - "Providers Settings Provider"
Cohesion: 0.04
Nodes (55): bankAccount, bankAccountHolder, bankName, _boolKeys, copyWith, courierEnabled, deliveryEnabled, dineInEnabled (+47 more)

### Community 4 - "Rekap Kas Screens"
Cohesion: 0.04
Nodes (50): amount, attendanceRecords, cashierId, cashShiftMovements, cashShifts, category, categoryId, createdAt (+42 more)

### Community 5 - "Config Supabase Tables"
Cohesion: 0.04
Nodes (6): _AccessErrorScreen, build, _LoadingScreen, null, onRetry, refresh

### Community 6 - "Screens Report Summary Cards"
Cohesion: 0.05
Nodes (44): activeEmployeesProvider, _actionColor, _actionLabel, _activeTab, _AttendanceBottomSheet, _AttendanceBottomSheetState, AttendanceFilterTab, AttendanceScreen (+36 more)

### Community 7 - "Config App Router"
Cohesion: 0.05
Nodes (40): _amountController, canClose, canMovement, _closeButton, _CloseShiftSheet, _CloseShiftSheetState, _closing, _closingController (+32 more)

### Community 8 - "Attendance Screens"
Cohesion: 0.05
Nodes (38): _actionBtn, _amberWarning, _amountController, _bg, _border, _buildPaymentMethodTab, canonicalCheckoutReceipt, checkout (+30 more)

### Community 9 - "Providers Rbac Provider"
Cohesion: 0.05
Nodes (39): _aggregateProductSales, build, cashCount, cashPercentage, cashTotal, copyWith, edcCount, edcPercentage (+31 more)

### Community 10 - "Inventory Screens"
Cohesion: 0.05
Nodes (38): amount, cashDifference, cashInTotal, cashOutTotal, cashSales, CashShift, CashShiftMovement, closedAt (+30 more)

### Community 11 - "Screens Cart Screen"
Cohesion: 0.05
Nodes (37): fromJson, GoodsReceipt, GoodsReceiptItem, id, invoiceId, invoiceItemId, isPosted, item (+29 more)

### Community 12 - "Models Saved Order"
Cohesion: 0.05
Nodes (33): AppDatabase, acknowledgeDelete, acknowledgeOperation, acknowledgeSave, claimNext, completeLocally, _db, _decodeDependencies (+25 more)

### Community 13 - "Branches Screens"
Cohesion: 0.05
Nodes (35): all, assignable, cashier, descriptions, inventoryAdjust, inventoryView, labelOf, labels (+27 more)

### Community 14 - "Providers Report Provider"
Cohesion: 0.06
Nodes (35): approvedAt, canApprove, canCancel, cancelledAt, cancelReason, canCount, canPost, canStart (+27 more)

### Community 15 - "Cash Shift Models"
Cohesion: 0.13
Nodes (30): ActiveEmployeesNotifier, AllEmployeesNotifier, build, RekapDateNotifier, ActiveShiftNotifier, ShiftHistoryNotifier, PurchaseInvoicesNotifier, PurchaseStatusFilterNotifier (+22 more)

### Community 16 - "Config Permissions"
Cohesion: 0.06
Nodes (29): SettingsState, _bgCanvas, _border, build, _buildDapurReceipt, _buildPembayaranReceipt, _buildTagihanReceipt, cashierName (+21 more)

### Community 17 - "Models Stock Opname Session"
Cohesion: 0.06
Nodes (31): appDatabaseProvider, build, cause, convertToSale, database, deleteOrder, _initialize, _isCurrentScope (+23 more)

### Community 18 - "Saved Order Repository"
Cohesion: 0.07
Nodes (28): BootstrapNotifier, bootstrapProvider, bootstrapServiceProvider, BootstrapState, BootstrapTaskState, BootstrapTaskStatus, build, copyWith (+20 more)

### Community 19 - "Screens Dashboard Screen"
Cohesion: 0.08
Nodes (30): _ActiveBranchSummary, branch, _BranchCard, _BranchContent, _BranchDetail, branches, _BranchList, createState (+22 more)

### Community 20 - "Cash Shift Screens"
Cohesion: 0.07
Nodes (25): _bluetooth, build, _checkBluetooth, createState, _devices, initState, _isBluetoothOn, _isScanning (+17 more)

### Community 21 - "Providers Saved Order Provider"
Cohesion: 0.07
Nodes (30): currentUserProvider, _barcodeController, build, _buildLabel, _categories, createState, _descriptionController, dispose (+22 more)

### Community 22 - "Services Receipt Preview"
Cohesion: 0.07
Nodes (27): _askReason, _cancelInvoice, canReverse, controller, _controllers, createState, dispose, _formKey (+19 more)

### Community 23 - "Screens Printer Settings Sheet"
Cohesion: 0.07
Nodes (28): _buildLine, costController, createState, _DateField, dispose, _dueDate, _formKey, _invoiceDate (+20 more)

### Community 24 - "Screens Tax Settings Screen"
Cohesion: 0.10
Nodes (25): Transaction, settingsProvider, _askVoidReason, build, _confirmVoid, show, _summaryRow, transaction (+17 more)

### Community 25 - "Models Saved Order Sync"
Cohesion: 0.09
Nodes (25): Register, authorizedRegistersProvider, build, clearBinding, create, _friendlyError, installationId, _installationIdFuture (+17 more)

### Community 26 - "Purchasing Screens"
Cohesion: 0.07
Nodes (27): barcode, category, copyWith, createdAt, createdBy, currentStock, description, fromJson (+19 more)

### Community 27 - "Purchasing Screens"
Cohesion: 0.07
Nodes (24): build, _buildDigitButton, _buildErrorMessage, _buildKeypad, _buildKeypadButton, _buildKeypadRow, _buildPinDots, createState (+16 more)

### Community 28 - "Models Product"
Cohesion: 0.08
Nodes (23): AddExpenseScreen, _AddExpenseScreenState, _addPresetAmount, _amountController, _amountFocusNode, _buildAmountCard, _buildCategoryGrid, _buildCategorySection (+15 more)

### Community 29 - "Attendance Widgets"
Cohesion: 0.08
Nodes (19): BranchService, _client, createBranch, fetchBranches, _providedClient, switchActiveBranch, updateBranch, _client (+11 more)

### Community 30 - "Screens Dashboard Screen"
Cohesion: 0.07
Nodes (26): countedAt, countedBy, countVersion, createdAt, discrepancy, expected, expectedAtCount, expectedSequence (+18 more)

### Community 31 - "Services Branch Service"
Cohesion: 0.11
Nodes (22): build, activeShiftProvider, profileProvider, branchesProvider, productsProvider, _currentScope, _readSavedOrderScope, build (+14 more)

### Community 32 - "Models Stock Opname Item"
Cohesion: 0.09
Nodes (25): dailySummaryProvider, selectedDateProvider, build, _buildCashFlowBreakdownCard, _buildContent, _buildDateNavBar, _buildEmptyExpensesState, _buildError (+17 more)

### Community 33 - "Screens Product Form Screen"
Cohesion: 0.08
Nodes (24): blocked, completedTransactionId, copyWith, createdAt, deviceId, fromDbJson, fromJson, id (+16 more)

### Community 34 - "Providers Register Provider"
Cohesion: 0.08
Nodes (22): aggregateId, aggregateVersion, clientSchemaVersion, conflictCode, dependencyIds, deviceId, fromJson, fromOutbox (+14 more)

### Community 35 - "Purchasing Providers"
Cohesion: 0.10
Nodes (23): build, _buildEmpty, _buildFilters, createState, dispose, _formKey, movement, _MovementTile (+15 more)

### Community 36 - "Purchasing Screens"
Cohesion: 0.09
Nodes (22): build, color, CustomDashedDivider, fontSize, height, isBold, isMono, isTop (+14 more)

### Community 37 - "Services Receipt Widgets"
Cohesion: 0.09
Nodes (20): filteredTransactionsProvider, AllTransactionsScreen, _AllTransactionsScreenState, _bg, _borderLight, build, _buildPillFilter, createState (+12 more)

### Community 38 - "Widgets App Drawer"
Cohesion: 0.09
Nodes (20): canCancel, cancelledAt, cancelReason, canReceive, createdAt, dueDate, fromJson, id (+12 more)

### Community 39 - "Purchasing Models"
Cohesion: 0.13
Nodes (23): activeSavedOrderIdProvider, activeSavedOrderNameProvider, cartItemCountProvider, cartProvider, cartTotalProvider, ticketDiscountProvider, ticketTotalsProvider, transactionServiceProvider (+15 more)

### Community 40 - "Screens All Transactions Screen"
Cohesion: 0.10
Nodes (14): appAccessProvider, AppAccessState, authEvent, onboarding, public, redirectForAccess, setup, transient (+6 more)

### Community 41 - "Purchasing Models"
Cohesion: 0.11
Nodes (15): buildReceiptDocument, _getItemNote, _pdfRow, printPdf, ReceiptPdfPrinter, _resolveCashier, shareReceiptPdf, exportPdf (+7 more)

### Community 42 - "Business Onboarding Providers"
Cohesion: 0.11
Nodes (17): _ActiveShiftCard, dailySalesProvider, build, _buildCard, _buildErrorCard, _buildLineChart, _buildLoadingCard, RevenueChartSection (+9 more)

### Community 43 - "Screens Report Expenses Section"
Cohesion: 0.10
Nodes (18): goToToday, nextDay, previousDay, refresh, select, addEmployee, AttendanceRepository, clockIn (+10 more)

### Community 44 - "Models Transaction"
Cohesion: 0.09
Nodes (21): address, BusinessOnboarding, BusinessSetupStep, businessType, BusinessTypeOption, businessTypeOptions, completedAt, description (+13 more)

### Community 45 - "Providers Product Provider"
Cohesion: 0.09
Nodes (19): _EmptyState, onCreate, onEdit, onRetry, onSetActive, owner, _ReadOnlyNotice, register (+11 more)

### Community 46 - "Services Stock Opname Service"
Cohesion: 0.09
Nodes (20): cashierId, createdAt, discountAmount, fromJson, id, invoiceNumber, isTaxExempt, isVoided (+12 more)

### Community 47 - "Providers Ticket Provider"
Cohesion: 0.13
Nodes (20): access, assignableRoles, build, canProvider, canWidget, child, deactivate, _friendly (+12 more)

### Community 48 - "Providers Stock Opname Provider"
Cohesion: 0.10
Nodes (21): build, _buildCalendarGrid, _buildDayCell, _buildHeader, _buildWeekdays, createState, _currentMonth, _endDate (+13 more)

### Community 49 - "Services Report Pdf Service"
Cohesion: 0.09
Nodes (21): approve, cancel, _client, createSession, errorText, getSession, getSessionItems, getSessions (+13 more)

### Community 50 - "Screens Cart Screen"
Cohesion: 0.12
Nodes (16): BranchesNotifier, branchServiceProvider, build, createBranch, _friendlyError, _mutateBranch, refresh, switchBranch (+8 more)

### Community 51 - "Widgets App Nav Rail"
Cohesion: 0.10
Nodes (18): amount, appliedDiscount, changeFor, computeTicketTotals, copyWith, discount, isTaxExempt, reset (+10 more)

### Community 52 - "Cash Shift Screens"
Cohesion: 0.11
Nodes (16): PinKeypad, _PinKeypadState, build, _codeController, createState, dispose, _formKey, initState (+8 more)

### Community 53 - "Attendance Widgets"
Cohesion: 0.10
Nodes (20): _askReason, _askVarianceReason, _buildDiscrepancyBadge, _buildFilterChip, _buildHeader, _buildItemCard, _buildReadOnlyState, _buildSearchAndFilter (+12 more)

### Community 54 - "Attendance Screens"
Cohesion: 0.10
Nodes (18): activeIcon, badgeCount, currentRoute, destination, _destinations, icon, isActive, isLocked (+10 more)

### Community 55 - "Business Onboarding Models"
Cohesion: 0.13
Nodes (19): dailyAttendanceProvider, rekapDateProvider, _autoRefreshTimer, build, _buildContent, _buildDateNavBar, _buildError, _buildRecapItem (+11 more)

### Community 56 - "Screens Custom Date Picker"
Cohesion: 0.11
Nodes (18): build, copyWith, endDate, fetchTodayTransactions, fetchTransactions, filter, getDailySalesSummary, getTodayStats (+10 more)

### Community 57 - "Config App Constants"
Cohesion: 0.11
Nodes (18): all, AppCategories, cashDb, edcDb, edcLabel, isCash, isEdc, isTransfer (+10 more)

### Community 58 - "Providers Cart Provider"
Cohesion: 0.13
Nodes (16): reportFilterProvider, _buildTabletBody, _border, build, _buildTab, _canShiftForward, _getDateRangeText, _getDurationBadge (+8 more)

### Community 59 - "Purchasing Repositories"
Cohesion: 0.13
Nodes (18): attendanceRepositoryProvider, _fetch, _handlePinSubmit, _showAddEmployeeDialog, build, _buildActionTile, _confirmToggleActive, createState (+10 more)

### Community 60 - "Stock Opname Screens"
Cohesion: 0.13
Nodes (17): build, cancelInvoice, errorText, _invalidateAfterMutation, match, postReceipt, purchaseStatusFilterProvider, PurchasingActionsNotifier (+9 more)

### Community 61 - "Screens Tablet Weekly Sales"
Cohesion: 0.11
Nodes (17): cancelInvoice, _client, _dateParam, fetchInvoice, fetchInvoices, fetchReceiptsForInvoice, fetchSuppliers, _invoiceColumns (+9 more)

### Community 62 - "Screens Cart Panel"
Cohesion: 0.14
Nodes (17): approve, build, cancelSession, createSession, _invalidateSession, post, recordCount, refresh (+9 more)

### Community 63 - "Providers Transaction Provider"
Cohesion: 0.11
Nodes (16): _showCart, _addItem, _border, _buildEmptyState, _buildFooter, _buildHeader, _CompactTicketItem, item (+8 more)

### Community 64 - "Utilities Date Format"
Cohesion: 0.11
Nodes (17): AppDateFormat, compactDate, compactDateTimestamp, dateLong, dateLongId, dateShort, dateShortId, dateTimeShort (+9 more)

### Community 65 - "Providers Branch Provider"
Cohesion: 0.11
Nodes (15): _, desktop, isDesktop, isLandscape, isLargeTablet, isTablet, isTabletLandscape, isTabletPortrait (+7 more)

### Community 66 - "Utilities Responsive"
Cohesion: 0.14
Nodes (11): recentTransactionsProvider, build, RecentTransactionsSection, build, _buildContent, _buildMethodBar, TabletPaymentMethodsCard, build (+3 more)

### Community 67 - "Branches Widgets"
Cohesion: 0.12
Nodes (12): _client, fetchMovements, InventoryService, _movementColumns, setOpeningStock, _client, createProduct, deleteProduct (+4 more)

### Community 68 - "Screens Tablet Metrics Row"
Cohesion: 0.18
Nodes (16): BranchManagementScreen, _BranchManagementScreenState, _MemberDialog, _MemberDialogState, build, StockOpnameDetailScreen, _StockOpnameDetailScreenState, build (+8 more)

### Community 69 - "Models Stock Movement"
Cohesion: 0.13
Nodes (7): reportDataProvider, build, _buildExportFooter, createState, _exportPdf, ReportScreen, _ReportScreenState

### Community 70 - "Screens Saved Orders Sheet"
Cohesion: 0.12
Nodes (17): _addressController, branch, BranchFormDialog, _BranchFormDialogState, build, _businessType, _businessTypes, createState (+9 more)

### Community 71 - "Providers Auth Provider"
Cohesion: 0.12
Nodes (16): _addressController, build, createState, dispose, _emailController, _emptyToNull, _formKey, initState (+8 more)

### Community 72 - "Rekap Kas Models"
Cohesion: 0.14
Nodes (15): todaySummaryProvider, productCountProvider, todayStatsProvider, build, StatsSection, amount, amountColor, bottomWidget (+7 more)

### Community 73 - "Services Saved Order Sync"
Cohesion: 0.11
Nodes (16): actorId, balanceAfter, fromJson, id, isInbound, movementType, notes, occurredAt (+8 more)

### Community 74 - "Business Onboarding Screens"
Cohesion: 0.11
Nodes (15): can, canAny, copyWith, createdAt, email, empty, fromJson, fullName (+7 more)

### Community 75 - "Rekap Kas Screens"
Cohesion: 0.12
Nodes (13): filteredProductsProvider, posCategoryProvider, posSearchQueryProvider, _addToCart, _buildCatalogPanel, _buildMobileCartBar, _categoryChip, createState (+5 more)

### Community 76 - "Stock Opname Screens"
Cohesion: 0.11
Nodes (6): _buildMobileScreen, _buildTabletScreen, _getGreeting, _getInitials, _quickActionItem, _refresh

### Community 77 - "Stock Opname Screens"
Cohesion: 0.12
Nodes (15): initState, SavedOrderSyncStatus, savedOrdersProvider, background, build, foreground, from, icon (+7 more)

### Community 78 - "Models Store Member"
Cohesion: 0.12
Nodes (14): build, _fetchCategories, goToToday, now, refresh, rekapKasRepositoryProvider, select, today (+6 more)

### Community 79 - "Screens Product List Screen"
Cohesion: 0.14
Nodes (13): authService, authServiceProvider, authStateProvider, build, _bumpAuthEpoch, fromJson, profileData, resendConfirmation (+5 more)

### Community 80 - "Models Branch"
Cohesion: 0.12
Nodes (9): ReportData, build, expense, report, build, _buildProductTile, report, ReportTopProducts (+1 more)

### Community 81 - "Screens Login Screen"
Cohesion: 0.12
Nodes (15): copyWith, DailySummary, date, expenses, fromAggregateJson, getTotalForCategory, grossIncome, isLocked (+7 more)

### Community 82 - "Screens Payment Methods Sheet"
Cohesion: 0.12
Nodes (12): SavedOrderRepository, _backoff, drain, _failureName, _isTransient, leaseDuration, _remote, _repository (+4 more)

### Community 83 - "Services Auth Service"
Cohesion: 0.13
Nodes (12): businessOnboardingProvider, build, build, BusinessTypeScreen, _BusinessTypeScreenState, _continue, createState, _icon (+4 more)

### Community 84 - "App"
Cohesion: 0.12
Nodes (8): _getInitials, onSearchChanged, _getProductIcon, TabletLowStockCard, ReceiptService, shareReceiptPdf, showReceiptDialog, showSampleReceiptDialog

### Community 85 - "Services Product Service"
Cohesion: 0.13
Nodes (15): build, canManage, createState, dispose, _emailController, _formKey, ManageAccessScreen, member (+7 more)

### Community 86 - "Business Onboarding Screens"
Cohesion: 0.12
Nodes (12): addExpense, createCategory, deleteCategory, deleteExpense, getCategories, getDailySummary, getExpensesByDate, getExpensesInRange (+4 more)

### Community 87 - "Purchasing Models"
Cohesion: 0.13
Nodes (14): build, _buildEmptyState, _buildFilterChip, _buildSessionCard, _buildStatusBadge, _buildStatusFilter, _createNewSession, createState (+6 more)

### Community 88 - "Stock Opname"
Cohesion: 0.12
Nodes (15): _askReason, _buildActions, _buildItemCard, _buildSummaryCard, _busy, _cancel, createState, _post (+7 more)

### Community 89 - "Screens Register Screen"
Cohesion: 0.13
Nodes (15): catalogCategoryProvider, _buildEmptyDashboard, _badge, build, _buildProductGrid, _categoryTab, createState, dispose (+7 more)

### Community 90 - "Screens Outlet Settings Sheet"
Cohesion: 0.14
Nodes (12): build, cashShiftActionsProvider, cashShiftRepositoryProvider, closeShift, _friendly, _invalidateAll, openShift, recordMovement (+4 more)

### Community 91 - "Attendance Models"
Cohesion: 0.12
Nodes (15): address, Branch, businessType, canManage, copyWith, fromJson, id, inventoryEnabled (+7 more)

### Community 92 - "Attendance Screens"
Cohesion: 0.13
Nodes (13): build, copyWith, filter, InventoryFilter, InventoryFilterNotifier, inventoryServiceProvider, movementType, productId (+5 more)

### Community 93 - "Attendance Repositories"
Cohesion: 0.17
Nodes (14): build, category, createProduct, deleteProduct, loadProducts, productsAsync, productServiceProvider, ProductsNotifier (+6 more)

### Community 94 - "Purchasing Screens"
Cohesion: 0.13
Nodes (13): _buildPhoneForm, _buildTabletForm, createState, dispose, _emailController, _formKey, _loginErrorMessage, LoginScreen (+5 more)

### Community 95 - "Rekap Kas Repositories"
Cohesion: 0.13
Nodes (8): _buildBadge, _buildDetailRow, _buildPrinterStatusBadge, createState, _getInitials, SettingsScreen, _SettingsScreenState, _showAccountDetailsSheet

### Community 96 - "Models Transaction Item"
Cohesion: 0.13
Nodes (15): _bankAccountController, _bankNameController, build, _buildField, _buildToggleTile, createState, dispose, _holderController (+7 more)

### Community 97 - "Screens Product Card"
Cohesion: 0.12
Nodes (14): authRedirectUrl, AuthService, authStateChanges, _client, currentUser, getProfile, passwordRecoveryRedirectUrl, refreshSession (+6 more)

### Community 98 - "Screens Settings Screen"
Cohesion: 0.14
Nodes (8): App, _AppState, build, createState, dispose, _savedOrderSyncLifecycle, routerProvider, SavedOrderSyncLifecycleObserver

### Community 99 - "Screens Order Methods Sheet"
Cohesion: 0.13
Nodes (13): AttendanceRecord, clockIn, clockOut, copyWith, createdAt, employeeId, employeeName, fromJson (+5 more)

### Community 100 - "Screens Shipping Methods Sheet"
Cohesion: 0.14
Nodes (13): _address, _addressField, BusinessProfileScreen, _BusinessProfileScreenState, createState, dispose, _formKey, _initialized (+5 more)

### Community 101 - "Services Transaction Service"
Cohesion: 0.13
Nodes (8): build, SetupCompleteScreen, build, child, closeDrawer, createState, openDrawer, scaffoldKey

### Community 102 - "Models Register"
Cohesion: 0.16
Nodes (14): finalize_stock_opname(session_id), Fitur Stok Opname, Integrasi Sistem Inventory, stores.inventory_enabled, Override Absolut Stok, Penyimpanan Progress Otomatis, Rekonsiliasi Stok, Row Level Security (+6 more)

### Community 103 - "Config App Access"
Cohesion: 0.14
Nodes (13): _agreeTerms, _buildBenefitCard, _confirmController, createState, dispose, _emailController, _formKey, _nameController (+5 more)

### Community 104 - "Attendance Widgets"
Cohesion: 0.14
Nodes (14): _addressController, build, _buildField, createState, dispose, initState, _isSaving, _nameController (+6 more)

### Community 105 - "Cash Shift Providers"
Cohesion: 0.14
Nodes (9): BusinessOnboardingRepository, _client, complete, fetch, saveBusinessProfile, saveBusinessType, apply, main (+1 more)

### Community 106 - "Cash Shift Repositories"
Cohesion: 0.16
Nodes (11): allEmployeesProvider, build, _buildEmployeeItem, _buildEmptyState, _buildError, createState, _getAvatarColor, _getInitials (+3 more)

### Community 107 - "Rekap Kas Models"
Cohesion: 0.15
Nodes (9): PurchaseInvoice, purchaseInvoicesProvider, build, _filters, invoice, _InvoiceCard, _openSuppliers, PurchaseListScreen (+1 more)

### Community 108 - "Screens Setting Item Tile"
Cohesion: 0.14
Nodes (12): _bgSurface, _border, build, CartItemTile, _deleteColor, item, onAdd, onRemove (+4 more)

### Community 109 - "Screens Login Screen"
Cohesion: 0.16
Nodes (8): OnboardingScreen, _PhoneOnboardingView, _TabletOnboardingView, AuthLogo, build, fontSize, showText, size

### Community 110 - "Utilities Adaptive Modal"
Cohesion: 0.14
Nodes (9): AuthEpochNotifier, build, bump, backgroundColor, iconColor, onPressed, openAppDrawer, scaffold (+1 more)

### Community 111 - "Screens Main Shell"
Cohesion: 0.14
Nodes (13): _atStockLimit, build, _buildControls, inventoryEnabled, onAdd, onRemove, onTap, _outOfStock (+5 more)

### Community 112 - "Screens Verify Email Screen"
Cohesion: 0.15
Nodes (13): build, _buildToggleTile, createState, _delivery, _dineIn, dispose, _hoursController, initState (+5 more)

### Community 113 - "Screens Auth Text Field"
Cohesion: 0.14
Nodes (12): checkoutSavedOrder, _client, createTransaction, fetchTodayTransactions, fetchTransactions, getDailySalesSummary, getTodayStats, _pageSize (+4 more)

### Community 114 - "Screens Report Date Filter"
Cohesion: 0.18
Nodes (10): expenseCategoriesProvider, build, _addCategory, build, createState, _deleteCategory, _emojiChoices, _isSaving (+2 more)

### Community 115 - "Screens Report Screen"
Cohesion: 0.15
Nodes (10): BootstrapService, clearForUser, isReady, manifestVersion, markReady, _prefix, requiredTasks, runTask (+2 more)

### Community 116 - "Business Onboarding Services"
Cohesion: 0.15
Nodes (11): _client, closeShift, _columns, fetchActiveShift, fetchHistory, fetchSummary, newCloseKey, newOpenKey (+3 more)

### Community 117 - "Providers Stock Opname Provider"
Cohesion: 0.15
Nodes (12): amount, categoryIcon, categoryId, categoryName, copyWith, createdAt, DailyExpense, description (+4 more)

### Community 118 - "Screens Reset Password Screen"
Cohesion: 0.15
Nodes (11): build, customLeading, icon, iconBgColor, iconColor, onTap, SettingItemTile, showDivider (+3 more)

### Community 119 - "Screens Report Screen"
Cohesion: 0.15
Nodes (12): discountAmount, discountedPrice, fromJson, id, productId, productName, productPrice, quantity (+4 more)

### Community 120 - "Screens Receipt Display Settings"
Cohesion: 0.19
Nodes (10): authNotifierProvider, build, _handleLogin, build, build, _handleRegister, _save, build (+2 more)

### Community 121 - "Utilities Date Range"
Cohesion: 0.15
Nodes (8): backgroundColor, clipBehavior, enableDrag, isDismissible, isScrollControlled, isTablet, maxWidth, useRootNavigator

### Community 122 - "Screens Auth Button"
Cohesion: 0.15
Nodes (11): AuthTextField, build, controller, hint, isPassword, keyboardType, label, obscureText (+3 more)

### Community 123 - "Services Rbac Service"
Cohesion: 0.17
Nodes (12): build, _buildToggleTile, _courier, createState, dispose, _feeController, initState, _save (+4 more)

### Community 124 - "Services Saved Order Sync"
Cohesion: 0.17
Nodes (10): _activating, _blocked, build, createState, dispose, _formKey, _reasonController, register (+2 more)

### Community 125 - "Services Saved Order Remote"
Cohesion: 0.17
Nodes (10): _avatarColor, build, _buildActionButton, _buildStatusSubtitle, employee, EmployeeGridItem, _initials, onTap (+2 more)

### Community 126 - "Business Onboarding Providers"
Cohesion: 0.18
Nodes (10): build, _confirmation, createState, dispose, _formKey, _loading, _obscure, _password (+2 more)

### Community 127 - "Business Onboarding Screens"
Cohesion: 0.17
Nodes (10): activeShiftId, activeShiftOwnerId, code, fromJson, hasOpenShift, id, isActive, label (+2 more)

### Community 128 - "Rekap Kas"
Cohesion: 0.18
Nodes (10): _cooldownSeconds, createState, dispose, email, _message, _remaining, _resend, _timer (+2 more)

### Community 129 - "Widgets Hamburger Button"
Cohesion: 0.17
Nodes (10): _bg, _border, build, _buildInfoRow, _buildPaperSizeOption, _buildTemplateCard, _navy, ReceiptDisplaySettingsScreen (+2 more)

### Community 130 - "Screens Pos Screen"
Cohesion: 0.17
Nodes (10): containsDay, DateRange, isSameDay, isToday, _jakartaOffset, nowJakarta, startOfDay, startOfNextDay (+2 more)

### Community 131 - "Rekap Kas Screens"
Cohesion: 0.18
Nodes (9): allPermissions, assignableRoles, _client, deactivateMember, fetchAccess, fetchMembers, RbacService, roleLabel (+1 more)

### Community 132 - "Rekap Kas Models"
Cohesion: 0.18
Nodes (6): _connectivity, didChangeAppLifecycleState, dispose, start, _started, _subscription

### Community 133 - "Models Cart Item"
Cohesion: 0.22
Nodes (7): deleteHeldOrder, fetchHeldOrders, SavedOrderRemoteDataSource, SavedOrderSyncRemoteDataSource, saveHeldOrder, SupabaseSavedOrderRemoteDataSource, syncOperation

### Community 134 - "Attendance Models"
Cohesion: 0.18
Nodes (8): CartItem, copyWith, fromJson, product, quantity, subtotal, toJson, Product

### Community 135 - "Attendance Providers"
Cohesion: 0.18
Nodes (10): AddExpenseScreen, AppLogger, Fitur Rekap Kas, Pencatatan Pengeluaran, RekapKasScreen, Ringkasan Kas Harian, Riverpod 3.x State Management, Riwayat Ringkasan 30 Hari (+2 more)

### Community 136 - "Cash Shift Providers"
Cohesion: 0.18
Nodes (10): ReportPeriod, build, _buildLineChart, chartHeight, _getDaysCount, _getInsightText, _getPeriodSubtitle, period (+2 more)

### Community 137 - "Purchasing Providers"
Cohesion: 0.18
Nodes (10): _border, build, _buildMetricTile, _greenSuccess, _redDanger, report, ReportSummaryCards, _textMuted (+2 more)

### Community 138 - "Models Profile"
Cohesion: 0.20
Nodes (8): AuthButton, backgroundColor, build, height, isLoading, label, onPressed, textColor

### Community 139 - "Providers Cart Provider"
Cohesion: 0.20
Nodes (9): address, email, fromJson, id, isActive, name, notes, phone (+1 more)

### Community 140 - "Screens Transaction Tile"
Cohesion: 0.20
Nodes (9): copyWith, ExpenseCategory, fromJson, icon, id, isDefault, name, storeId (+1 more)

### Community 141 - "Config Supabase Config"
Cohesion: 0.20
Nodes (7): _buildDrawerFooter, _buildDrawerHeader, _buildMenuItem, _buildProfileCardContent, _buildSectionHeader, currentRoute, _navigate

### Community 142 - "Business Onboarding Repositories"
Cohesion: 0.20
Nodes (8): _border, build, _buildMethodItem, report, ReportPaymentMethods, _textMuted, _textPrimary, _textSecondary

### Community 143 - "Services Inventory Service"
Cohesion: 0.22
Nodes (8): copyWith, createdAt, Employee, fromJson, id, isActive, name, toJson

### Community 144 - "Utilities Orientation"
Cohesion: 0.28
Nodes (9): CashShiftActionsNotifier, shiftHistoryProvider, build, CashShiftScreen, _RegisterContextCard, build, RegisterManagementScreen, registerManagementProvider (+1 more)

### Community 145 - "Services Receipt Service"
Cohesion: 0.28
Nodes (9): goodsReceiptsProvider, purchaseInvoiceDetailProvider, suppliersProvider, build, PurchaseDetailScreen, build, PurchaseFormScreen, _PurchaseFormScreenState (+1 more)

### Community 146 - "Local App Database G"
Cohesion: 0.28
Nodes (6): recentSummariesProvider, build, _buildError, _buildList, RiwayatRekapKasScreen, RiwayatScreen

### Community 147 - "Utilities App Logger"
Cohesion: 0.22
Nodes (8): createdAt, email, fromJson, fullName, id, Profile, storeId, toJson

### Community 148 - "Attendance Widgets"
Cohesion: 0.25
Nodes (5): client, initialize, supabaseAnonKey, SupabaseConfig, supabaseUrl

### Community 149 - "Screens Setting Group Card"
Cohesion: 0.25
Nodes (6): _, apply, defaultForSide, deviceShortestSide, OrientationPolicy, orientationsForSide

### Community 150 - "Utilities Idempotency"
Cohesion: 0.38
Nodes (4): LocalSavedOrder, LocalSavedOrdersCompanion, SyncOutboxCompanion, SyncOutboxData

### Community 151 - "Attendance Screens"
Cohesion: 0.29
Nodes (5): AppLogger, debug, error, info, warning

### Community 152 - "Rekap Kas Screens"
Cohesion: 0.29
Nodes (5): build, isCard, onTap, transaction, TransactionTile

### Community 153 - "Utilities Currency Formatter"
Cohesion: 0.29
Nodes (5): build, children, SettingGroupCard, title, trailing

### Community 154 - "Config Feature Flags"
Cohesion: 0.33
Nodes (3): Idempotency, newKey, _random

### Community 155 - "Rekap Kas Screens"
Cohesion: 0.33
Nodes (5): CurrencyFormatter, format, formatCurrency, formatNumber, formatted

### Community 156 - "Local App Database"
Cohesion: 0.40
Nodes (3): FeatureFlags, isAbsensiEnabled, isRekapKasEnabled

## Knowledge Gaps
- **2059 isolated node(s):** `accent`, `accentContainer`, `accentLight`, `accentMuted`, `accentSurface` (+2054 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 2254 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **6 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `settingsProvider` connect `Screens Tax Settings Screen` to `Models Transaction Item`, `Widgets Hamburger Button`, `Providers Settings Provider`, `Models Stock Movement`, `Purchasing Models`, `Attendance Widgets`, `Rekap Kas Screens`, `Stock Opname Screens`, `Screens Verify Email Screen`, `Cash Shift Screens`, `Providers Saved Order Provider`, `Attendance Screens`, `Screens Register Screen`, `Services Rbac Service`, `Providers Transaction Provider`, `Rekap Kas Repositories`, `Services Branch Service`?**
  _High betweenness centrality (0.006) - this node is a cross-community bridge._
- **What connects `accent`, `accentContainer`, `accentLight` to the rest of the system?**
  _2059 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Config App Theme` be split into smaller, more focused modules?**
  _Cohesion score 0.02631578947368421 - nodes in this community are weakly interconnected._
- **Why does `_` connect `Providers Branch Provider` to `Utilities Responsive`, `Services Saved Order Sync`, `Screens Login Screen`?**
  _High betweenness centrality (0.006) - this node is a cross-community bridge._
- **Should `Local App Database` be split into smaller, more focused modules?**
  _Cohesion score 0.028169014084507043 - nodes in this community are weakly interconnected._
- **Why does `AppDatabase` connect `Models Saved Order` to `Local App Database`, `Models Stock Opname Session`?**
  _High betweenness centrality (0.006) - this node is a cross-community bridge._
- **Should `Local App Database G` be split into smaller, more focused modules?**
  _Cohesion score 0.028169014084507043 - nodes in this community are weakly interconnected._