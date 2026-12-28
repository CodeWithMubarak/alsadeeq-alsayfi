import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:alsiddiq_factory/core/constants/app_assets.dart';
import 'package:alsiddiq_factory/data/services/catalog_service.dart';
import 'package:alsiddiq_factory/data/services/image_upload_codec.dart';
import 'package:alsiddiq_factory/data/services/site_content_service.dart';
import 'package:alsiddiq_factory/presentation/widgets/category_card.dart';
import 'package:alsiddiq_factory/data/models/category_model.dart';
import 'package:alsiddiq_factory/presentation/widgets/product_image_view.dart';
import 'package:alsiddiq_factory/presentation/widgets/studio_image_viewer.dart';

Uint8List _decodeUriBytes(String dataUri) {
  final comma = dataUri.indexOf(',');
  return base64Decode(dataUri.substring(comma + 1));
}

void main() {
  test('ImageUploadCodec preserves high-res product JPGs and transparent PNGs bit-for-bit', () {
    // 1. Real 2400x2400 product JPG (~806 KB binary -> ~1.1M base64)
    final jpgFile = File('assets/images/ac_thulth_01.jpg');
    expect(jpgFile.existsSync(), isTrue);
    final jpgBytes = jpgFile.readAsBytesSync();
    final jpgUri = ImageUploadCodec.encodeBytesLosslessFirst(
      jpgBytes,
      fileName: 'ac_thulth_01.jpg',
    );
    expect(jpgUri, isNotNull);
    expect(jpgUri!.startsWith('data:image/jpeg;base64,'), isTrue);
    final outJpgBytes = _decodeUriBytes(jpgUri);
    expect(outJpgBytes, equals(jpgBytes));
    final outJpgImg = img.decodeImage(outJpgBytes)!;
    expect(outJpgImg.width, 2400);
    expect(outJpgImg.height, 2400);

    // 2. Real transparent PNG logo (889x885, ~234 KB binary)
    final pngFile = File('assets/images/alsadeeq_logo_hq_v6.png');
    expect(pngFile.existsSync(), isTrue);
    final pngBytes = pngFile.readAsBytesSync();
    final pngUri = ImageUploadCodec.encodeBytesLosslessFirst(
      pngBytes,
      fileName: 'alsadeeq_logo_hq_v6.png',
    );
    expect(pngUri, isNotNull);
    expect(pngUri!.startsWith('data:image/png;base64,'), isTrue);
    final outPngBytes = _decodeUriBytes(pngUri);
    expect(outPngBytes, equals(pngBytes));
    final outPngImg = img.decodeImage(outPngBytes)!;
    expect(outPngImg.width, 889);
    expect(outPngImg.height, 885);
    expect(outPngImg.hasAlpha, isTrue);

    // 3. Large 2400x2400 transparent PNG (~4.24 MB binary -> ~5.66M base64) stays lossless
    final bigPngFile = File('assets/images/ac_exact_clean_v4.png');
    expect(bigPngFile.existsSync(), isTrue);
    final bigPngBytes = bigPngFile.readAsBytesSync();
    final bigPngUri = ImageUploadCodec.encodeBytesLosslessFirst(
      bigPngBytes,
      fileName: 'ac_exact_clean_v4.png',
    );
    expect(bigPngUri, isNotNull);
    final outBigBytes = _decodeUriBytes(bigPngUri!);
    expect(outBigBytes, equals(bigPngBytes));
    final outBigImg = img.decodeImage(outBigBytes)!;
    expect(outBigImg.width, 2400);
    expect(outBigImg.height, 2400);
    expect(outBigImg.hasAlpha, isTrue);

    // 4. Measure old compressed output (<=1000px & small maxBase64Chars) vs new lossless output
    img.Image oldDownscale(img.Image src, int maxDim) => src.width >= src.height
        ? img.copyResize(src, width: maxDim)
        : img.copyResize(src, height: maxDim);

    String encodeLegacyJpg(Uint8List raw, int limit) {
      final d = oldDownscale(img.decodeImage(raw)!, 1000);
      for (final step in const [
        (dim: 900, quality: 82),
        (dim: 760, quality: 74),
        (dim: 620, quality: 66),
        (dim: 480, quality: 58),
      ]) {
        final r = d.width > step.dim || d.height > step.dim
            ? oldDownscale(d, step.dim)
            : d;
        final b = Uint8List.fromList(img.encodeJpg(r, quality: step.quality));
        final uri = 'data:image/jpeg;base64,${base64Encode(b)}';
        if (uri.length <= limit) return uri;
      }
      return '';
    }

    final legacyThulth = encodeLegacyJpg(jpgBytes, 135000);
    final legacyThulthBytes = _decodeUriBytes(legacyThulth);
    final legacyThulthImg = img.decodeImage(legacyThulthBytes)!;

    final legacyBig = encodeLegacyJpg(bigPngBytes, 190000);
    final legacyBigBytes = _decodeUriBytes(legacyBig);
    final legacyBigImg = img.decodeImage(legacyBigBytes)!;

    // ignore: avoid_print
    print(
      'CMP_THULTH_01 | orig=2400x2400/${(jpgBytes.length / 1024).toStringAsFixed(1)}KB '
      '| before=${legacyThulthImg.width}x${legacyThulthImg.height}/${(legacyThulthBytes.length / 1024).toStringAsFixed(1)}KB '
      '| after=${outJpgImg.width}x${outJpgImg.height}/${(outJpgBytes.length / 1024).toStringAsFixed(1)}KB',
    );
    // ignore: avoid_print
    print(
      'CMP_AC_CLEAN_V4 | orig=2400x2400/${(bigPngBytes.length / 1024).toStringAsFixed(1)}KB '
      '| before=${legacyBigImg.width}x${legacyBigImg.height}/${(legacyBigBytes.length / 1024).toStringAsFixed(1)}KB '
      '| after=${outBigImg.width}x${outBigImg.height}/${(outBigBytes.length / 1024).toStringAsFixed(1)}KB',
    );
    // ignore: avoid_print
    print(
      'CMP_LOGO_HQ_V6 | orig=889x885/${(pngBytes.length / 1024).toStringAsFixed(1)}KB '
      '| after=${outPngImg.width}x${outPngImg.height}/${(outPngBytes.length / 1024).toStringAsFixed(1)}KB alpha=${outPngImg.hasAlpha}',
    );
  });

  test('ImageUploadCodec never upscales low-resolution images', () {
    final small = img.Image(width: 280, height: 290);
    final same = ImageUploadCodec.resizeDownOnly(small, maxDimension: 2400);
    expect(same.width, 280);
    expect(same.height, 290);
  });

  test('MediaChunkCodec splits and reassembles oversized images losslessly', () {
    final bigPayload =
        'data:image/png;base64,${List.filled(2150000, 'A').join()}';
    final parts = MediaChunkCodec.splitLossless(bigPayload);
    expect(parts.length, 4);
    for (final part in parts) {
      expect(
        part.length,
        lessThanOrEqualTo(MediaChunkCodec.safeSingleDocChars),
      );
    }
    final restored = MediaChunkCodec.reassembleLossless(
      parts,
      expectedLength: bigPayload.length,
    );
    expect(restored, equals(bigPayload));

    final broken = MediaChunkCodec.reassembleLossless(
      parts.take(3).toList(),
      expectedLength: bigPayload.length,
    );
    expect(broken, isNull);
  });

  testWidgets('CategoryCard delegates rendering to ProductImageView with high quality',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: CategoryCard(
          category: const CategoryModel(
            id: 'test_cat',
            title: 'قسم تجريبي',
            description: 'وصف',
            imageUrl: 'assets/images/ac_exact_clean_v4.png',
            iconCode: 'ac_unit',
            productCount: 1,
          ),
          onTap: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(ProductImageView), findsOneWidget);
    final imgView =
        tester.widget<ProductImageView>(find.byType(ProductImageView));
    expect(imgView.fit, BoxFit.contain);
  });

  test('Cable tray category PNG stays high-res with transparent corners and zero dark RGB bleed', () {
    final ctFile = File('assets/images/cable_tray_full_v1.png');
    expect(ctFile.existsSync(), isTrue);
    final ctImg = img.decodeImage(ctFile.readAsBytesSync())!;
    expect(ctImg.width, 2385);
    expect(ctImg.height, 2400);
    expect(ctImg.hasAlpha, isTrue);

    for (final pt in const [(0, 0), (2384, 0), (0, 2399), (2384, 2399)]) {
      final p = ctImg.getPixel(pt.$1, pt.$2);
      expect(p.a.toInt(), 0);
    }
  });

  test('Lightweight WebP preview thumbnails exist while full-res product photos stay untouched', () {
    final thumbPath =
        AppAssets.previewAssetFor('assets/images/ac_exact_clean_v4.png');
    expect(thumbPath, 'assets/thumbs/ac_exact_clean_v4.webp');
    expect(File(thumbPath).existsSync(), isTrue);
    expect(File(thumbPath).lengthSync(), lessThan(150 * 1024));

    // Product gallery high-res photos are never replaced by preview thumbnails
    const fullProductImg = 'assets/images/ac_thulth_01.jpg';
    expect(AppAssets.previewAssetFor(fullProductImg), fullProductImg);

    // Fast progressive WebP display layer exists for gallery & product views
    final fastDisplay = AppAssets.fastDisplayAssetFor(fullProductImg);
    expect(fastDisplay, 'assets/thumbs/ac_thulth_01.webp');
    expect(File(fastDisplay).existsSync(), isTrue);
    expect(File(fastDisplay).lengthSync(), lessThan(200 * 1024));
    expect(File(fullProductImg).existsSync(), isTrue);

    // Cloud chunk tokens across all categories (AC, refrigerators, boxes, electrical)
    const cloudChunkTokens = [
      'fs_media://p_4a30400b_2bace600_4107026', // ac_thulth_musallah cover (4.1MB)
      'fs_media://p_2dca5c1f_12579000_4166218', // ac_thulth_clay cover (4.1MB)
      'fs_media://p_4ab13bb0_267c800_4246538', // ac_01 cover (4.2MB)
      'fs_media://p_62117fa3_41b9ea00_4476978', // ac_02 cover (4.4MB)
      'fs_media://p_6d135698_1dc9e200_3790630', // prod_1797681420757 cover (3.7MB)
      'fs_media://p_5c12693c_296ec400_3769794', // prod_1797681478466 cover (3.7MB)
      'fs_media://p_7217e3d8_67b14200_4473938', // lac_jumbo_50 cover (4.4MB)
      'fs_media://p_5bd28e80_6a683500_4162562', // refrigerator 40L cover (4.1MB)
      'fs_media://p_5b73bea3_4e56400_3665550', // refrigerator 70L cover (3.6MB)
      'fs_media://p_374d132b_27bcdc00_3585586', // refrigerator 70L hanging cover
      'fs_media://p_50cee024_65d7ba00_4123254', // refrigerator 100L cover
      'fs_media://p_79997eb0_1dd2f800_4231078', // refrigerator 200L cover
      'fs_media://p_44d9fb34_6eabc500_3851634', // refrigerator 200L hanging cover
      'fs_media://p_44cc336c_35451600_5605014', // boxes coast cover (5.6MB)
      'fs_media://p_63ba606c_abe9200_5124638', // boxes coast buildings cover (5.1MB)
      'fs_media://p_1dc27b70_7fc84e80_4514422', // boxes shabwah cover (4.5MB)
      'fs_media://p_734641a7_3134100_3882442', // electrical panels cover (3.8MB)
      // Newly recovered tokens (ref_01, cable trays, AC ducts, refrigerators, boxes, panels)
      'fs_media://p_31baf8d5_d80cf00_3233714', // ref_01 cover
      'fs_media://p_744bfc68_293d5c00_5307230', // cable tray cover
      'fs_media://p_16742b77_42b1e780_4778286', // cable tray gallery
      'fs_media://p_573e8c8_7ce82a00_5871090', // cable tray gallery
      'fs_media://p_6a20245c_73e8f9c0_5589350', // cable tray gallery
      'fs_media://p_b571689_70104200_5958838', // cable tray gallery
      'fs_media://p_8d76bb7_3a8bc300_4814258', // ac ducts cover
      'fs_media://p_32b1b534_43116400_4160298', // ref 40L
      'fs_media://p_51a9009c_2dc6ab00_3663310', // ref 70L
      'fs_media://p_78783fa4_281a5800_3583574', // ref 70L hanging
      'fs_media://p_2f7aca2e_3a7dedc0_4129874', // ref 100L
      'fs_media://p_541683c4_7b2a5400_4228818', // ref 200L
      'fs_media://p_7f4d8f28_4dcffe00_2926010', // boxes wadi
      'fs_media://p_2d62bc5_c537000_3749690', // boxes buildings 1
      'fs_media://p_48470f19_25f4fc00_5122870', // boxes buildings 2
      'fs_media://p_25e3ad4_15a2b600_3880718', // electrical panels
    ];
    for (final token in cloudChunkTokens) {
      final fast = AppAssets.fastDisplayAssetFor(token);
      expect(fast, startsWith('assets/thumbs/'));
      expect(File(fast).existsSync(), isTrue);
      expect(File(fast).lengthSync(), lessThan(150 * 1024));
    }

    // All recovered Firestore tokens map cleanly to untouched original assets for zoom
    for (final token in [
      'fs_media://p_31baf8d5_d80cf00_3233714',
      'fs_media://p_744bfc68_293d5c00_5307230',
      'fs_media://p_4a30400b_2bace600_4107026',
      'fs_media://p_2dca5c1f_12579000_4166218',
      'fs_media://p_4ab13bb0_267c800_4246538',
      'fs_media://p_8d76bb7_3a8bc300_4814258',
    ]) {
      final orig = AppAssets.originalAssetFor(token);
      expect(orig, startsWith('assets/images/'));
      expect(File(orig).existsSync(), isTrue);
      expect(File(orig).lengthSync(), greaterThan(500 * 1024));
    }
  });

  testWidgets('StudioImageViewer loads untouched archived original for zoom',
      (WidgetTester tester) async {
    const token = 'fs_media://p_31baf8d5_d80cf00_3233714';
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: StudioImageViewer(
            images: [token],
            initialIndex: 0,
            productId: 'ref_01',
          ),
        ),
      ),
    );
    await tester.pump();
    final pv = tester.widget<ProductImageView>(find.byType(ProductImageView));
    expect(pv.imageUrl, 'assets/images/p_31baf8d5_d80cf00_3233714.png');
    expect(pv.fastPlaceholderUrl, 'assets/thumbs/p_31baf8d5_d80cf00_3233714.webp');
    expect(pv.fit, BoxFit.contain);
  });

  test('CatalogService retains untouched fs_media roots and split parts during product edits', () {
    final retained = CatalogService.resolveRetainedMediaChunkIds(
      imageUrls: const [
        'fs_media://p_existing_multi',
        'fs_media://p_existing_single',
      ],
      newChunkIds: const ['p_newly_uploaded'],
      existingChunkDocs: const [
        MapEntry('p_existing_multi_p0', {'data': 'part0', 'partOf': 'p_existing_multi'}),
        MapEntry('p_existing_multi', {
          'parts': ['p_existing_multi_p0', 'p_existing_multi_p1'],
          'totalLength': 1000,
        }),
        MapEntry('p_existing_multi_p1', {'data': 'part1'}),
        MapEntry('p_existing_single', {'data': 'single'}),
        MapEntry('p_removed_old', {'parts': ['p_removed_old_p0']}),
        MapEntry('p_removed_old_p0', {'data': 'old', 'partOf': 'p_removed_old'}),
      ],
    );

    expect(retained.contains('p_existing_multi'), isTrue);
    expect(retained.contains('p_existing_multi_p0'), isTrue);
    expect(retained.contains('p_existing_multi_p1'), isTrue);
    expect(retained.contains('p_existing_single'), isTrue);
    expect(retained.contains('p_newly_uploaded'), isTrue);
    expect(retained.contains('p_removed_old'), isFalse);
    expect(retained.contains('p_removed_old_p0'), isFalse);
  });

  test('All AppAssets mapped local thumbnails and originals exist on disk', () {
    final source = File('lib/core/constants/app_assets.dart').readAsStringSync();
    final assetRegex = RegExp(r"'(assets/(?:images|thumbs)/[^']+)'");
    final paths = assetRegex.allMatches(source).map((m) => m.group(1)!).toSet();
    expect(paths.length, greaterThanOrEqualTo(180));
    for (final p in paths) {
      expect(File(p).existsSync(), isTrue, reason: 'Missing bundled asset: $p');
    }

    // Inline data:image URIs matching exported categories/ACs resolve deterministically
    final refCatBytes = File('assets/images/cat_refrigerators_imageUrl.webp')
        .readAsBytesSync();
    final refDataUri = 'data:image/webp;base64,${base64Encode(refCatBytes)}';
    expect(
      AppAssets.fastDisplayAssetFor(refDataUri),
      'assets/thumbs/cat_refrigerators_imageUrl.webp',
    );
    expect(
      AppAssets.originalAssetFor(refDataUri),
      'assets/images/cat_refrigerators_imageUrl.webp',
    );

    // SiteContent promo banner sc_media token resolves locally without Firestore
    const promoToken =
        'sc_media://slot_homePromoBannerImage_5c979dbf_38957a00_3232350';
    expect(
      AppAssets.fastDisplayAssetFor(promoToken),
      'assets/thumbs/slot_homePromoBannerImage_5c979dbf_38957a00_3232350.webp',
    );
    expect(
      AppAssets.originalAssetFor(promoToken),
      'assets/images/slot_homePromoBannerImage_5c979dbf_38957a00_3232350.png',
    );
  });

  testWidgets(
      'Storefront disables Firestore media chunk fetching and resolves inline/local assets without spinners',
      (WidgetTester tester) async {
    CatalogService.instance.debugSetDisableCloudMediaFetchingForTest(true);
    addTearDown(
      () => CatalogService.instance.debugSetDisableCloudMediaFetchingForTest(false),
    );
    SiteContentService.instance.disableCloudMediaFetching();
    addTearDown(
      () => SiteContentService.instance
          .debugSetDisableCloudMediaFetchingForTest(false),
    );
    expect(CatalogService.instance.isCloudMediaFetchingDisabled, isTrue);
    expect(SiteContentService.instance.isCloudMediaFetchingDisabled, isTrue);

    // Bundled token is NOT missing; unrecoverable absent token immediately reports missing
    expect(
      CatalogService.instance
          .isMediaTokenMissing('fs_media://p_31baf8d5_d80cf00_3233714'),
      isFalse,
    );
    expect(
      CatalogService.instance
          .isMediaTokenMissing('fs_media://p_missing_absent_token_999'),
      isTrue,
    );

    // Inline data:image URI for an air conditioner gallery item renders via Image.asset when fast thumb exists
    final inlineBytes =
        File('assets/images/d_6c5b8dce_b0fb858_98243.jpg').readAsBytesSync();
    final inlineUri = 'data:image/jpeg;base64,${base64Encode(inlineBytes)}';
    expect(
      AppAssets.fastDisplayAssetFor(inlineUri),
      'assets/thumbs/d_6c5b8dce_b0fb858_98243.webp',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ProductImageView(
          imageUrl: inlineUri,
          upgradeToOriginal: false,
          fit: BoxFit.contain,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    final imgWidget = tester.widget<Image>(find.byType(Image));
    expect(imgWidget.image, isA<AssetImage>());
    expect(
      (imgWidget.image as AssetImage).assetName,
      'assets/thumbs/d_6c5b8dce_b0fb858_98243.webp',
    );
  });

  test('web/index.html omits initial loading spinner overlay while preserving parallel preload', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html.contains('app-splash'), isFalse);
    expect(html.contains('splash-spinner'), isFalse);
    expect(html.contains('جاري تحميل الكتالوج والصور'), isFalse);
    expect(html.contains('window.__alsadeeqPreload'), isTrue);
  });

  test('All refrigerator v3 PNGs and crisp WebP display assets exist and map cleanly', () {
    const sampleRefCovers = [
      'assets/images/ref_cat_afd60b4a46.png',
      'assets/images/ref_cat_b61a5d0d4c.png',
      'assets/images/ref_cat_aff18bbb08.png',
      'assets/images/ref_cat_94fb963f2b.png',
      'assets/images/ref_cat_2e5aec1b0e.png',
      'assets/images/ref_cat_cbed321dde.png',
      'assets/images/ref_cat_48f32e3f7c.png',
    ];
    for (final orig in sampleRefCovers) {
      final thumb = AppAssets.fastDisplayAssetFor(orig);
      expect(thumb, startsWith('assets/thumbs/ref_cat_'));
      expect(File(orig).existsSync(), isTrue);
      expect(File(thumb).existsSync(), isTrue);
      expect(AppAssets.originalAssetFor(orig), orig);
    }

    const elecAndTrayAssets = [
      'assets/images/elec_cat_4c964ca1c1.png',
      'assets/images/tray_cat_0d72466a15.png',
      'assets/images/box_cat_956a378225.png',
      'assets/images/box_cat_958fc23634.png',
      'assets/images/box_cat_5c6f45d565.png',
      'assets/images/box_cat_34cb2d0d41.png',
      'assets/images/box_cat_656dd32c13.png',
    ];
    for (final orig in elecAndTrayAssets) {
      final thumb = AppAssets.fastDisplayAssetFor(orig);
      expect(thumb, startsWith('assets/thumbs/'));
      expect(File(orig).existsSync(), isTrue);
      expect(File(thumb).existsSync(), isTrue);
      expect(AppAssets.originalAssetFor(orig), orig);
    }
  });
}
