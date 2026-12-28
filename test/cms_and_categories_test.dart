import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alsiddiq_factory/data/models/category_model.dart';
import 'package:alsiddiq_factory/data/models/product_model.dart';
import 'package:alsiddiq_factory/data/models/subcategory_model.dart';
import 'package:alsiddiq_factory/data/services/admin_auth_service.dart';
import 'package:alsiddiq_factory/data/services/catalog_service.dart';
import 'package:alsiddiq_factory/data/services/site_content_service.dart';
import 'package:alsiddiq_factory/main.dart';
import 'package:alsiddiq_factory/presentation/screens/admin/admin_dashboard_screen.dart';
import 'package:alsiddiq_factory/presentation/screens/category/category_screen.dart';
import 'package:alsiddiq_factory/presentation/screens/contact/contact_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CatalogService.instance.init();
    await SiteContentService.instance.init();
    await SiteContentService.instance.debugResetToDefaults();
    AdminAuthService.instance.debugResetTestOverride();
  });

  tearDown(() async {
    CatalogService.instance.debugSetBatchCommitOverride(null);
    await SiteContentService.instance.debugResetToDefaults();
    AdminAuthService.instance.debugResetTestOverride();
  });

  test('SiteContentService updates texts, logs revisions, protects used images, and restores previous versions', () async {
    final content = SiteContentService.instance;
    final originalTitle = content.text('appTitle');
    expect(originalTitle, 'الصديق الصيفي');

    // Update text and verify revision record
    final err = await content.updateText('homeAnnouncement', 'خصومات الصيف متاحة الآن');
    expect(err, isNull);
    expect(content.text('homeAnnouncement'), 'خصومات الصيف متاحة الآن');
    expect(content.revisions, isNotEmpty);

    final latest = content.revisions.first;
    expect(latest.targetKey, 'homeAnnouncement');
    expect(latest.beforeValue, '');
    expect(latest.afterValue, 'خصومات الصيف متاحة الآن');
    expect(latest.editedAt.isNotEmpty, isTrue);

    // Restore previous version
    final restoreErr = await content.restoreRevision(latest);
    expect(restoreErr, isNull);
    expect(content.text('homeAnnouncement'), '');

    // Image usage protection check
    const sharedImg = 'assets/images/alsadeeq_logo_hq_v6.png';
    expect(
      content.isImageUrlStillUsed(
        sharedImg,
        excludingSlotKey: 'homePromoBannerImage',
      ),
      isTrue,
    );
    expect(
      content.isImageUrlStillUsed(
        'https://example.com/unused-image-xyz.png',
        excludingSlotKey: 'homePromoBannerImage',
      ),
      isFalse,
    );
  });

  test('Subcategories CRUD, ordering, visibility, and cross-category move keep products linked', () async {
    final catalog = CatalogService.instance;
    expect(catalog.categories.length, greaterThanOrEqualTo(6));
    expect(catalog.products.length, greaterThanOrEqualTo(13));

    // Add 2 subcategories under air_conditioners
    await catalog.addSubcategory(
      const SubcategoryModel(
        id: 'sub_test_1',
        parentCategoryId: 'air_conditioners',
        title: 'مكيفات فرعية 1',
        description: 'وصف فرعي أول',
      ),
    );
    await catalog.addSubcategory(
      const SubcategoryModel(
        id: 'sub_test_2',
        parentCategoryId: 'air_conditioners',
        title: 'مكيفات فرعية 2',
      ),
    );

    expect(
      catalog.getSubcategoriesByCategory('air_conditioners').length,
      greaterThanOrEqualTo(2),
    );

    // Reorder sub_test_2 above sub_test_1
    await catalog.moveSubcategoryOrder('sub_test_2', -1);
    final subsAfterReorder =
        catalog.getSubcategoriesByCategory('air_conditioners');
    expect(subsAfterReorder.first.id, 'sub_test_2');

    // Add a product attached to sub_test_1
    await catalog.addProduct(
      const ProductModel(
        id: 'prod_linked_sub_test',
        categoryId: 'air_conditioners',
        subcategoryId: 'sub_test_1',
        name: 'منتج مرتبط بقسم فرعي',
        code: 'SUB-01',
        shortDescription: 'وصف قصير',
        detailedDescription: 'وصف تفصيلي',
        imageUrl: 'assets/images/ac_side.png',
        specifications: {},
      ),
    );

    // Move sub_test_1 to refrigerators -> linked product must move too!
    final moveErr =
        await catalog.moveSubcategoryToParent('sub_test_1', 'refrigerators');
    expect(moveErr, isNull);
    final movedSub = catalog.getSubcategoryById('sub_test_1');
    expect(movedSub?.parentCategoryId, 'refrigerators');
    final movedProd = catalog.getProductById('prod_linked_sub_test');
    expect(movedProd?.categoryId, 'refrigerators');
    expect(movedProd?.subcategoryId, 'sub_test_1');

    // Hide subcategory
    await catalog.toggleSubcategoryVisibility('sub_test_1');
    expect(
      catalog
          .getSubcategoriesByCategory('refrigerators', visibleOnly: true)
          .any((s) => s.id == 'sub_test_1'),
      isFalse,
    );

    // Clean up test entities without touching core catalog items
    await catalog.deleteSubcategory('sub_test_1');
    await catalog.deleteSubcategory('sub_test_2');
    // Product stays intact after deleting subcategory (with empty subcategoryId)
    expect(catalog.getProductById('prod_linked_sub_test')?.subcategoryId, '');
    await catalog.deleteProduct('prod_linked_sub_test');

    // Main category ordering & visibility toggle (then restore original state)
    final firstId = catalog.categories.first.id;
    final secondId = catalog.categories[1].id;
    await catalog.moveCategoryOrder(secondId, -1);
    expect(catalog.categories.first.id, secondId);
    await catalog.moveCategoryOrder(secondId, 1);
    expect(catalog.categories.first.id, firstId);

    await catalog.toggleCategoryVisibility(secondId);
    expect(
      catalog.visibleCategories.any((c) => c.id == secondId),
      isFalse,
    );
    await catalog.toggleCategoryVisibility(secondId);
    expect(
      catalog.visibleCategories.any((c) => c.id == secondId),
      isTrue,
    );
  });

  testWidgets('Storefront reflects live SiteContent changes immediately without rebuild',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const AlsiddiqFactoryApp());
    await tester.pump();
    expect(find.text('أقسام المنتجات الرئيسية'), findsOneWidget);

    // Edit home announcement & section title live
    await SiteContentService.instance.updatePageTexts({
      'homeAnnouncement': 'إعلان تجريبي حي للزوار',
      'homeCategoriesTitle': 'أقسام المصنع المحدثة',
    });
    await tester.pump();
    expect(find.text('إعلان تجريبي حي للزوار'), findsOneWidget);
    expect(find.text('أقسام المصنع المحدثة'), findsOneWidget);

    // Contact screen reflects live edits too
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContactScreen(onNavigate: (_) {}),
        ),
      ),
    );
    await tester.pump();
    await SiteContentService.instance.updateText(
      'contactHeaderTitle',
      'عنوان تواصل ديناميكي',
    );
    await tester.pump();
    expect(find.text('عنوان تواصل ديناميكي'), findsOneWidget);
  });

  testWidgets('Admin Dashboard includes Site Content card, live editor preview, save, and revision restore',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AdminAuthService.instance.debugSetTestState(
      status: AdminAuthStatus.authorized,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AdminDashboardScreen(
            isStandalone: true,
            onNavigate: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('إدارة محتوى الموقع'), findsWidgets);
    expect(find.text('فتح محرر النصوص والصور'), findsOneWidget);

    // Open site content editor tab
    await tester.tap(find.text('فتح محرر النصوص والصور'));
    await tester.pumpAndSettle();
    expect(find.text('محرر محتوى الموقع المباشر'), findsOneWidget);
    expect(find.text('معاينة قبل الحفظ'), findsOneWidget);

    // Edit the site title in editor and inspect live preview before saving
    final firstField = find.byType(TextField).at(1);
    await tester.enterText(firstField, 'الصديق الصيفي الحديث');
    await tester.pump();
    expect(find.text('معاينة قبل الحفظ:'), findsOneWidget);
    expect(find.text('الصديق الصيفي الحديث'), findsWidgets);

    // Save changes and confirm live service + revision history updated
    await tester.ensureVisible(find.text('حفظ التغييرات (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ التغييرات (1)'));
    await tester.pumpAndSettle();
    expect(SiteContentService.instance.text('appTitle'), 'الصديق الصيفي الحديث');

    // Open Revisions tab & check entry exists
    await tester.ensureVisible(find.text('سجل التعديلات').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجل التعديلات').last);
    await tester.pumpAndSettle();
    expect(find.text('استعادة هذه النسخة'), findsWidgets);
  });

  test('Atomic batch rollback prevents saving content or categories when revision commit fails', () async {
    final content = SiteContentService.instance;
    final catalog = CatalogService.instance;
    final beforeTitle = content.text('appTitle');
    final beforeMedia = content.media('heroLogo');
    final beforeCat = catalog.categories.first;
    final beforeRevCount = content.revisions.length;

    // 1. Simulate revision/cloud batch failure on SiteContentService text update
    content.debugSetBatchCommitOverride((payload, revisions) async {
      expect(revisions.isNotEmpty, isTrue);
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Simulated revision failure',
      );
    });
    final textErr = await content.updateText('appTitle', 'اسم مرفوض');
    expect(textErr, isNotNull);
    expect(content.text('appTitle'), beforeTitle);
    expect(content.revisions.length, beforeRevCount);

    // 2. Simulate network failure on SiteContentService media slot update
    content.debugSetBatchCommitOverride((payload, revisions) async {
      throw Exception('Simulated network drop');
    });
    final mediaErr = await content.updateMediaSlot(
      'heroLogo',
      url: 'https://example.com/blocked.png',
      alt: 'alt blocked',
    );
    expect(mediaErr, isNotNull);
    expect(content.media('heroLogo').url, beforeMedia.url);
    expect(content.revisions.length, beforeRevCount);
    content.debugSetBatchCommitOverride(null);

    // 3. Simulate revision/cloud batch failure on CatalogService category & subcategory ops
    catalog.debugSetBatchCommitOverride((revisions) async {
      throw Exception('Simulated batch commit failure');
    });
    final catErr = await catalog.updateCategory(
      beforeCat.copyWith(title: 'قسم لم يعتمد'),
    );
    expect(catErr, isNotNull);
    expect(catalog.getCategoryById(beforeCat.id)?.title, beforeCat.title);
    expect(content.revisions.length, beforeRevCount);

    final subCountBefore = catalog.subcategories.length;
    final subErr = await catalog.addSubcategory(
      const SubcategoryModel(
        id: 'sub_failed_atomic',
        parentCategoryId: 'air_conditioners',
        title: 'فرعي فاشل',
      ),
    );
    expect(subErr, isNotNull);
    expect(catalog.subcategories.length, subCountBefore);
    expect(content.revisions.length, beforeRevCount);

    // 4. Verify moveSubcategoryToParent also rolls back cleanly on batch failure
    catalog.debugSetBatchCommitOverride(null);
    await catalog.addSubcategory(
      const SubcategoryModel(
        id: 'sub_rollback_move',
        parentCategoryId: 'air_conditioners',
        title: 'فرعي لاختبار التراجع',
      ),
    );
    await catalog.addProduct(
      const ProductModel(
        id: 'prod_rollback_move',
        categoryId: 'air_conditioners',
        subcategoryId: 'sub_rollback_move',
        name: 'منتج ثابت',
        code: 'RB-01',
        shortDescription: 'وصف',
        detailedDescription: 'تفصيل',
        imageUrl: 'assets/images/ac_side.png',
        specifications: {},
      ),
    );

    catalog.debugSetBatchCommitOverride((revisions) async {
      throw Exception('Batch move failed');
    });
    final moveErr =
        await catalog.moveSubcategoryToParent('sub_rollback_move', 'boxes');
    expect(moveErr, isNotNull);
    expect(
      catalog.getSubcategoryById('sub_rollback_move')?.parentCategoryId,
      'air_conditioners',
    );
    expect(
      catalog.getProductById('prod_rollback_move')?.categoryId,
      'air_conditioners',
    );

    catalog.debugSetBatchCommitOverride(null);
    await catalog.deleteSubcategory('sub_rollback_move');
    await catalog.deleteProduct('prod_rollback_move');
  });

  test('Revision-referenced images stay protected from deletion and restore cleanly', () async {
    final content = SiteContentService.instance;
    const imgV1 = 'https://example.com/v1_logo.png';
    const imgV2 = 'https://example.com/v2_logo.png';
    const imgV3 = 'https://example.com/v3_logo.png';

    await content.updateMediaSlot('heroLogo', url: imgV1, alt: 'Alt V1');
    await content.updateMediaSlot('heroLogo', url: imgV2, alt: 'Alt V2');
    await content.updateMediaSlot('heroLogo', url: imgV3, alt: 'Alt V3');

    // imgV1 and imgV2 are no longer active, but remain protected because revisions reference them
    expect(
      content.isImageUrlStillUsed(
        imgV1,
        candidateChunkId: 'slot_heroLogo_v1',
      ),
      isTrue,
    );
    expect(
      content.isImageUrlStillUsed(
        'https://example.com/never-used.png',
        candidateChunkId: 'slot_never',
      ),
      isFalse,
    );

    // Also test chunk reference protection
    final chunkRev = content.buildRevision(
      targetType: 'site_media',
      targetKey: 'heroLogo',
      pageId: 'identity_footer',
      pageName: 'صورة الشعار',
      beforeValue: '{"url":"sc_media://slot_old_chunk_99","alt":"Chunk Alt"}',
      afterValue: '{"url":"$imgV3","alt":"Alt V3"}',
    );
    expect(
      content.isImageUrlStillUsed(
        'data:image/png;base64,OLD',
        candidateChunkId: 'slot_old_chunk_99',
        additionalRevisions: [chunkRev],
      ),
      isTrue,
    );

    // Find revision that replaced imgV1 -> imgV2 and restore imgV1 cleanly
    final revToV1 = content.revisions.firstWhere(
      (r) => r.targetType == 'site_media' && r.beforeValue.contains(imgV1),
    );
    final restoreErr = await content.restoreRevision(revToV1);
    expect(restoreErr, isNull);
    expect(content.media('heroLogo').url, imgV1);
    expect(content.media('heroLogo').alt, 'Alt V1');
  });

  testWidgets('Admin product dialog pre-fills Thulth card descriptions & bullets and CMS edits update cards live', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // 1. Update fallback card description and bullets from SiteContentService
    await SiteContentService.instance.updateText(
      'thulthMusallahCardDesc',
      'وصف مخصص لمكيف ثلث جدار مسلح من لوحة التحكم',
    );
    await SiteContentService.instance.updateText(
      'thulthMusallahCardBullets',
      'ميزة مخصصة 1\nميزة مخصصة 2',
    );

    final clayProd = CatalogService.instance.getProductById('ac_thulth_clay')!;
    expect(
      SiteContentService.instance.resolveProductCardDescription(clayProd),
      'وصف مخصص لمكيف ثلث جدار مسلح من لوحة التحكم',
    );
    expect(
      SiteContentService.instance.resolveProductCardHighlights(clayProd),
      ['ميزة مخصصة 1', 'ميزة مخصصة 2'],
    );

    // 2. Verify Admin Dashboard pre-fills the visible card description in edit dialog
    AdminAuthService.instance.debugSetTestState(
      status: AdminAuthStatus.authorized,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AdminDashboardScreen(
            isStandalone: true,
            onNavigate: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إدارة المنتجات'));
    await tester.pumpAndSettle();

    expect(find.text('وصف مخصص لمكيف ثلث جدار مسلح من لوحة التحكم'), findsOneWidget);
    await tester.tap(find.byTooltip('تعديل المنتج').first);
    await tester.pumpAndSettle();

    expect(find.text('وصف مخصص لمكيف ثلث جدار مسلح من لوحة التحكم'), findsWidgets);
    expect(find.text('ميزة مخصصة 1\nميزة مخصصة 2'), findsOneWidget);
  });

  testWidgets('Strict cloud mode never flashes deleted seed or stale cached products before server verification', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'alsadeeq_products_v4': '[{"id":"deleted_legacy","categoryId":"boxes","name":"منتج محذوف قديم","code":"DEL-1","shortDescription":"","detailedDescription":"","imageUrl":"assets/images/box_top_v2.png"}]',
      'alsadeeq_categories_v6': '[{"id":"cable_trays","title":"قسم محذوف قديم","description":"","imageUrl":"assets/images/cable_tray_full_v1.png","iconCode":"cable","productCount":2}]',
    });

    final catalog = CatalogService.instance;
    addTearDown(() async {
      catalog.debugSetStrictCloudForTest(false);
      await catalog.init();
    });

    catalog.debugSetStrictCloudForTest(true);
    await catalog.init();

    // Legacy localStorage keys must be cleared and stale items never exposed
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('alsadeeq_products_v4'), isFalse);
    expect(prefs.containsKey('alsadeeq_categories_v6'), isFalse);
    expect(catalog.categories, isEmpty);
    expect(catalog.products, isEmpty);
    expect(catalog.isCategoriesReady, isFalse);
    expect(catalog.isCategoryReady('boxes'), isFalse);

    // CategoryScreen shows spinner while awaiting server confirmation (no box_01/box_02 flash)
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CategoryScreen(
            categoryId: 'boxes',
            onNavigate: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.textContaining('IP65'), findsNothing);
    expect(find.text('منتج محذوف قديم'), findsNothing);

    // Applying server snapshot renders strictly verified live items only
    catalog.debugApplyServerCategoriesForTest([
      const CategoryModel(
        id: 'boxes',
        title: 'صناديق العدادات',
        description: 'وصف',
        imageUrl: 'assets/images/box_top_v2.png',
        iconCode: 'inventory_2',
        productCount: 1,
      ),
    ]);
    catalog.debugApplyServerCategorySnapshotForTest('boxes', [
      const ProductModel(
        id: 'prod_1798117933052',
        categoryId: 'boxes',
        name: 'صناديق عدادات الساحل',
        code: 'BX-1',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_top_v2.png',
        specifications: {},
      ),
    ]);
    await tester.pump();

    expect(find.text('صناديق عدادات الساحل'), findsOneWidget);
    expect(find.textContaining('IP65'), findsNothing);
    expect(find.text('منتج محذوف قديم'), findsNothing);
  });

  testWidgets(
      'CategoryScreen shows single-line description with inline قراءة المزيد and expands on tap',
      (WidgetTester tester) async {
    const longDesc =
        'يضم هذا القسم مجموعة متكاملة من صناديق العدادات الكهربائية بتصاميم ومقاسات متنوعة تناسب المباني السكنية والتجارية وتتوفر بخيارات متعددة مقاومة للصدأ.';
    final catalog = CatalogService.instance;
    catalog.debugSetStrictCloudForTest(true);
    addTearDown(() => catalog.debugSetStrictCloudForTest(false));
    catalog.debugApplyServerCategoriesForTest([
      const CategoryModel(
        id: 'boxes',
        title: 'صناديق العدادات',
        description: longDesc,
        imageUrl: 'assets/images/box_top_v2.png',
        iconCode: 'inventory_2',
        productCount: 0,
      ),
    ]);
    catalog.debugApplyServerCategorySnapshotForTest('boxes', const []);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: CategoryScreen(
              categoryId: 'boxes',
              onNavigate: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final readMoreFinder = find.text('قراءة المزيد');
    final descHeadingFinder = find.text('وصف منتجات القسم');
    final snippetFinder = find.text(longDesc);
    expect(readMoreFinder, findsOneWidget);
    expect(descHeadingFinder, findsOneWidget);
    expect(snippetFinder, findsOneWidget);

    final descHeadingWidget = tester.widget<Text>(descHeadingFinder);
    expect(descHeadingWidget.style?.fontWeight, FontWeight.w900);
    expect(descHeadingWidget.style?.color, const Color(0xFF14171A));
    expect(
      tester.getRect(descHeadingFinder).bottom,
      lessThanOrEqualTo(tester.getRect(readMoreFinder).top),
    );

    final snippetWidget = tester.widget<Text>(snippetFinder);
    expect(snippetWidget.maxLines, 1);

    // Same vertical row check on mobile width
    final snippetRect = tester.getRect(snippetFinder);
    final readMoreRect = tester.getRect(readMoreFinder);
    expect((snippetRect.center.dy - readMoreRect.center.dy).abs(), lessThan(8.0));
    expect(snippetRect.height, lessThan(34.0));

    // Tap "قراءة المزيد" to reveal full multi-line description
    await tester.tap(readMoreFinder);
    await tester.pumpAndSettle();

    expect(find.text('قراءة المزيد'), findsNothing);
    expect(find.text('عرض أقل'), findsOneWidget);
    expect(find.text('وصف منتجات القسم'), findsOneWidget);
    final expandedWidget = tester.widget<Text>(find.text(longDesc));
    expect(expandedWidget.maxLines, isNull);
    expect(tester.getRect(find.text(longDesc)).height, greaterThan(45.0));

    // Tap "عرض أقل" to collapse back to single-line + inline قراءة المزيد
    await tester.tap(find.text('عرض أقل'));
    await tester.pumpAndSettle();
    expect(find.text('قراءة المزيد'), findsOneWidget);
    expect(tester.widget<Text>(find.text(longDesc)).maxLines, 1);
  });

  testWidgets(
      'CategoryScreen hides verbose description/bullets on product cards and applies hover glow on desktop',
      (WidgetTester tester) async {
    final catalog = CatalogService.instance;
    catalog.debugSetStrictCloudForTest(true);
    addTearDown(() => catalog.debugSetStrictCloudForTest(false));
    catalog.debugApplyServerCategoriesForTest([
      const CategoryModel(
        id: 'air_conditioners',
        title: 'المكيفات',
        description: 'وصف قسم المكيفات',
        imageUrl: 'assets/images/ac_main.png',
        iconCode: 'ac_unit',
        productCount: 1,
      ),
    ]);
    catalog.debugApplyServerCategorySnapshotForTest('air_conditioners', [
      const ProductModel(
        id: 'ac_thulth_musallah',
        categoryId: 'air_conditioners',
        name: 'مكيف ثلث جدار مسلح',
        code: 'AC-TM',
        shortDescription: 'وصف بطاقة فرعية يجب إخفاؤه',
        detailedDescription: 'ميزة فرعية 1\nميزة فرعية 2',
        imageUrl: 'assets/images/ac_main.png',
        specifications: {},
      ),
    ]);

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    String? navigatedRoute;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: CategoryScreen(
              categoryId: 'air_conditioners',
              onNavigate: (r) => navigatedRoute = r,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verbose description & bullet highlights must NOT appear on sub-product cards
    expect(find.textContaining('وصف بطاقة فرعية يجب إخفاؤه'), findsNothing);
    expect(find.textContaining('ميزة فرعية'), findsNothing);
    expect(find.textContaining('مناسب للتركيب على جدار'), findsNothing);
    expect(find.text('مكيف ثلث جدار مسلح'), findsOneWidget);
    expect(find.text('عرض كافة صور المنتج او الاستفسار'), findsOneWidget);

    // Desktop mouse hover activates emerald glow without throwing
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('مكيف ثلث جدار مسلح')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('عرض كافة صور المنتج او الاستفسار'));
    expect(navigatedRoute, '/product/ac_thulth_musallah');
  });

  test('CatalogService sorts products by explicit sortOrder before id fallback', () {
    final catalog = CatalogService.instance;
    catalog.debugSetStrictCloudForTest(true);
    addTearDown(() => catalog.debugSetStrictCloudForTest(false));

    catalog.debugApplyServerCategorySnapshotForTest('boxes', [
      const ProductModel(
        id: 'prod_1798118662762',
        categoryId: 'boxes',
        name: 'صناديق عدادات عمائر',
        code: '',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_cat_34cb2d0d41.png',
        specifications: {},
        sortOrder: 4,
      ),
      const ProductModel(
        id: 'prod_1798457133175',
        categoryId: 'boxes',
        name: 'صناديق عدادات',
        code: '',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_cat_656dd32c13.png',
        specifications: {},
        sortOrder: 5,
      ),
      const ProductModel(
        id: 'prod_1798119613845',
        categoryId: 'boxes',
        name: 'صناديق عدادات عمائر',
        code: '',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_cat_5c6f45d565.png',
        specifications: {},
        sortOrder: 3,
      ),
      const ProductModel(
        id: 'prod_1798112426594',
        categoryId: 'boxes',
        name: 'صناديق عدادات الوادي',
        code: '',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_cat_956a378225.png',
        specifications: {},
        sortOrder: 1,
      ),
      const ProductModel(
        id: 'prod_1798117933052',
        categoryId: 'boxes',
        name: 'صناديق عدادات الساحل',
        code: '',
        shortDescription: '',
        detailedDescription: '',
        imageUrl: 'assets/images/box_cat_958fc23634.png',
        specifications: {},
        sortOrder: 2,
      ),
    ]);

    final sorted = catalog.getProductsByCategory('boxes');
    expect(sorted.map((p) => p.id).toList(), [
      'prod_1798112426594',
      'prod_1798117933052',
      'prod_1798119613845',
      'prod_1798118662762',
      'prod_1798457133175',
    ]);
    expect(sorted.map((p) => p.sortOrder).toList(), [1, 2, 3, 4, 5]);
  });

  test('CatalogService falls back to verified bundled catalog when mobile network blocks Firestore on first visit', () async {
    SharedPreferences.setMockInitialValues({});
    final catalog = CatalogService.instance;
    addTearDown(() => catalog.debugSetStrictCloudForTest(false));

    catalog.debugSetStrictCloudForTest(true);
    await catalog.init();

    // Still strict before fallback/server response
    expect(catalog.isCategoriesReady, isFalse);
    expect(catalog.categories, isEmpty);

    // When mobile data blocks or times out Firestore on first visit, fallback populates verified 6 categories & ordered boxes
    catalog.debugActivateOfflineFallbackForTest('__categories__');
    catalog.debugActivateOfflineFallbackForTest('cat:boxes');

    expect(catalog.isCategoriesReady, isTrue);
    expect(catalog.categories.length, 6);
    expect(catalog.isCategoryReady('boxes'), isTrue);
    final boxes = catalog.getProductsByCategory('boxes');
    expect(boxes.length, 5);
    expect(boxes.map((p) => p.sortOrder).toList(), [1, 2, 3, 4, 5]);
  });
}
