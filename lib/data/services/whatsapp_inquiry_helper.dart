import 'package:url_launcher/url_launcher.dart';
import '../models/category_model.dart';
import '../models/product_model.dart';
import '../models/subcategory_model.dart';
import 'site_content_service.dart';

/// Builds pre-filled Arabic WhatsApp inquiry messages and permanent direct
/// image URLs dynamically from the active catalog product, subcategory, and
/// image position (editable live from Admin via [SiteContentService]).
class WhatsAppInquiryHelper {
  static const String publicStorefrontOrigin = 'https://alsadeeq-alsayfi.pages.dev';
  static const String defaultSalesPhone = '777416219';

  static const String subjectPriceAndAvailability = 'السعر والتوفر';
  static const String subjectStrawTypes = 'أنواع القش';
  static const String subjectStrawPrice = 'سعر القش';
  static const String subjectFacadeTypes = 'أنواع الواجهات';
  static const String subjectFiberglassPrice = 'سعر الفيبر جلاس';
  static const String subjectElectricalWiring = 'ربط كهرباء المكيف';

  /// Default ordered inquiry topics for the 11 gallery images in all small
  /// air conditioner sections (`categoryId == 'air_conditioners'`).
  static const Map<int, String> defaultSmallAcImageTopics = {
    1: subjectPriceAndAvailability,
    2: subjectPriceAndAvailability,
    3: subjectPriceAndAvailability,
    4: subjectPriceAndAvailability,
    5: subjectPriceAndAvailability,
    6: subjectFacadeTypes,
    7: subjectFiberglassPrice,
    8: subjectStrawPrice,
    9: subjectElectricalWiring,
    10: subjectPriceAndAvailability,
    11: subjectPriceAndAvailability,
  };

  /// Returns the SiteContent key for a small AC 1-based image number (`1..11`).
  static String? topicFieldKeyForSmallAcImage(int imageNumber) {
    if (imageNumber < 1 || imageNumber > 11) return null;
    return 'waAcTopic$imageNumber';
  }

  /// Extracts the displayed product/subsection name dynamically from registered
  /// models without manual duplication.
  static String resolveProductTitle({
    required ProductModel product,
    SubcategoryModel? subcategory,
  }) {
    final subTitle = subcategory?.title.trim() ?? '';
    if (subTitle.isNotEmpty) {
      return subTitle;
    }
    return product.name.trim();
  }

  /// Returns true for small AC models (quarter/third/fifth wall & clay)
  /// whose gallery images use the ordered 1..11 inquiry template, excluding
  /// custom neck/duct fabrication products («الرقاب») which stay price-only.
  static bool isAirConditionerInquiryProduct(ProductModel product) {
    if (product.categoryId != 'air_conditioners') return false;
    final cleanName = product.name.trim();
    if (product.id == 'prod_1798270216917' ||
        cleanName.contains('رقاب') ||
        cleanName.contains('دكت')) {
      return false;
    }
    return true;
  }

  /// Resolves the inquiry subject for [imageUrl] at 0-based [imageIndex].
  /// For small air conditioner models, reads the Admin-configurable topic
  /// from [SiteContentService] (`waAcTopic1..11`) with exact ordered defaults;
  /// neck/duct fabrication («الرقاب») always uses «السعر والتوفر».
  static String resolveInquirySubject({
    required ProductModel product,
    required String imageUrl,
    int imageIndex = 0,
    SiteContentService? siteContent,
  }) {
    final imageNumber = imageIndex + 1;
    if (product.categoryId == 'air_conditioners') {
      if (!isAirConditionerInquiryProduct(product)) {
        return subjectPriceAndAvailability;
      }
      final fieldKey = topicFieldKeyForSmallAcImage(imageNumber);
      final defaultTopic =
          defaultSmallAcImageTopics[imageNumber] ?? subjectPriceAndAvailability;
      if (fieldKey != null) {
        final content = siteContent ?? SiteContentService.instance;
        final configured = content.nonEmptyText(fieldKey, defaultTopic);
        if (configured.isNotEmpty) return configured;
      }
      return defaultTopic;
    }

    if (product.categoryId == 'large_air_conditioners') {
      return subjectPriceAndAvailability;
    }

    final clean = imageUrl.trim().toLowerCase();
    if (clean.contains('facade') ||
        cleanNameContains(clean, 'wajh') ||
        clean.contains('واجهة') ||
        clean.contains('واجهات')) {
      return subjectFacadeTypes;
    }
    return subjectPriceAndAvailability;
  }

  static bool cleanNameContains(String value, String needle) =>
      value.contains(needle);

  /// Resolves an in-site direct product photo URL (`/#/product/<id>?photo=<N>`)
  /// so clicking the WhatsApp link always opens the referenced photo cleanly
  /// inside the website UI itself.
  static String resolveDirectImageUrl(
    String imageUrl, {
    required String productId,
    int imageIndex = 0,
    String origin = publicStorefrontOrigin,
  }) {
    final photoNumber = imageIndex + 1;
    return '$origin/#/product/$productId?photo=$photoNumber';
  }

  static String normalizePhoneForWaMe(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '967$defaultSalesPhone';
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.startsWith('967')) return digits;
    return '967$digits';
  }

  static String buildInquiryMessage({
    required ProductModel product,
    required String imageUrl,
    int imageIndex = 0,
    CategoryModel? category,
    SubcategoryModel? subcategory,
    SiteContentService? siteContent,
    String origin = publicStorefrontOrigin,
  }) {
    final productTitle = resolveProductTitle(
      product: product,
      subcategory: subcategory,
    );
    final subject = resolveInquirySubject(
      product: product,
      imageUrl: imageUrl,
      imageIndex: imageIndex,
      siteContent: siteContent,
    );
    final directUrl = resolveDirectImageUrl(
      imageUrl,
      productId: product.id,
      imageIndex: imageIndex,
      origin: origin,
    );

    if (product.categoryId == 'air_conditioners' ||
        product.categoryId == 'large_air_conditioners') {
      return [
        'السلام عليكم ورحمة الله وبركاته،',
        'أرغب في الاستفسار عن المنتج التالي:',
        '',
        '• المنتج: $productTitle.',
        '• موضوع الاستفسار: $subject.',
        '• الصورة المرجعية: $directUrl',
      ].join('\n');
    }

    return [
      'السلام عليكم ورحمة الله وبركاته:',
      '',
      'أرغب في الاستفسار عن المنتج التالي:',
      '',
      'المنتج: $productTitle',
      '',
      'موضوع الاستفسار: $subject',
      '',
      'الصورة المرجعية: $directUrl',
    ].join('\n');
  }

  static String buildWhatsAppUri({
    required String phone,
    required ProductModel product,
    required String imageUrl,
    int imageIndex = 0,
    CategoryModel? category,
    SubcategoryModel? subcategory,
    SiteContentService? siteContent,
    String origin = publicStorefrontOrigin,
  }) {
    final normalizedPhone = normalizePhoneForWaMe(phone);
    final message = buildInquiryMessage(
      product: product,
      imageUrl: imageUrl,
      imageIndex: imageIndex,
      category: category,
      subcategory: subcategory,
      siteContent: siteContent,
      origin: origin,
    );
    return 'https://wa.me/$normalizedPhone?text=${Uri.encodeComponent(message)}';
  }

  static Future<bool> launchWhatsAppUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    return false;
  }
}
