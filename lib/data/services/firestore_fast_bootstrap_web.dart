import 'dart:convert';
import 'dart:js_interop';

@JS('__alsadeeqPreload.getCategoriesJson')
external JSPromise<JSString?>? _jsGetCategoriesJson();

@JS('__alsadeeqPreload.getSubcategoriesJson')
external JSPromise<JSString?>? _jsGetSubcategoriesJson();

@JS('__alsadeeqPreload.getSiteContentJson')
external JSPromise<JSString?>? _jsGetSiteContentJson();

@JS('__alsadeeqPreload.fetchCategoryProductsJson')
external JSPromise<JSString?>? _jsFetchCategoryProductsJson(
  JSString categoryId,
);

@JS('__alsadeeqPreload.fetchSingleProductJson')
external JSPromise<JSString?>? _jsFetchSingleProductJson(JSString productId);

Future<List<Map<String, dynamic>>?> takePreloadedCategories() async {
  try {
    final promise = _jsGetCategoriesJson();
    if (promise == null) return null;
    final raw = (await promise.toDart)?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  } catch (_) {
    return null;
  }
}

Future<List<Map<String, dynamic>>?> takePreloadedSubcategories() async {
  try {
    final promise = _jsGetSubcategoriesJson();
    if (promise == null) return null;
    final raw = (await promise.toDart)?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>?> takePreloadedSiteContent() async {
  try {
    final promise = _jsGetSiteContentJson();
    if (promise == null) return null;
    final raw = (await promise.toDart)?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    return Map<String, dynamic>.from(decoded);
  } catch (_) {
    return null;
  }
}

Future<List<Map<String, dynamic>>?> fetchCategoryProductsFast(
  String categoryId,
) async {
  try {
    final promise = _jsFetchCategoryProductsJson(categoryId.toJS);
    if (promise == null) return null;
    final raw = (await promise.toDart)?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    return decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  } catch (_) {
    return null;
  }
}

Future<({bool found, Map<String, dynamic>? data})?> fetchSingleProductFast(
  String productId,
) async {
  try {
    final promise = _jsFetchSingleProductJson(productId.toJS);
    if (promise == null) return null;
    final raw = (await promise.toDart)?.toDart;
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final found = decoded['found'] == true;
    final rawData = decoded['data'];
    if (!found) {
      return (found: false, data: null);
    }
    if (rawData is Map) {
      return (found: true, data: Map<String, dynamic>.from(rawData));
    }
    return null;
  } catch (_) {
    return null;
  }
}
