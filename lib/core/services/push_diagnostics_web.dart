import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// What this browser says about notifications, for «تشخيص الإشعارات». Every
/// step is guarded: a missing API is a line saying so, never an error.
Future<List<(String, String)>> readPushDiagnostics() async {
  final rows = <(String, String)>[];
  void add(String label, Object? value) => rows.add((label, '$value'));

  final window = web.window as JSObject;
  final navigator = web.window.navigator as JSObject;
  final standalone = web.window.matchMedia('(display-mode: standalone)').matches ||
      (navigator.getProperty<JSAny?>('standalone'.toJS)?.dartify() == true);
  add('مفتوح من أيقونة الشاشة الرئيسية', standalone ? 'أيوه' : 'لا');
  add('المتصفح', web.window.navigator.userAgent);

  final permission = window.has('Notification')
      ? (window.getProperty<JSObject>('Notification'.toJS))
          .getProperty<JSAny?>('permission'.toJS)
          ?.dartify()
      : 'مش موجود';
  add('إذن الإشعارات', permission);
  add('الشارة على الأيقونة', navigator.has('setAppBadge') ? 'متاحة' : 'مش متاحة');

  try {
    final registrations = (await web.window.navigator.serviceWorker
            .getRegistrations()
            .toDart)
        .toDart;
    if (registrations.isEmpty) add('Service worker', 'مفيش');
    for (final r in registrations) {
      final state = r.active?.state ?? (r.waiting != null ? 'waiting' : '—');
      String? endpoint;
      try {
        final sub = await r.pushManager.getSubscription().toDart;
        endpoint = sub == null ? null : Uri.parse(sub.endpoint).host;
      } catch (_) {}
      add(
        'Service worker ${Uri.parse(r.scope).path}',
        '$state — اشتراك: ${endpoint ?? 'مفيش'}',
      );
    }
  } catch (e) {
    add('Service worker', 'تعذّر القراءة: $e');
  }

  try {
    final cache = await web.window.caches.open('sabtawya-pushlog').toDart;
    final saved = await cache.match('/__pushlog'.toJS).toDart;
    if (saved == null) {
      add('آخر إشعارات وصلت للجهاز', 'ولا واحد لسه');
    } else {
      final list = (await saved.json().toDart).dartify();
      if (list is List) {
        for (final e in list) {
          if (e is! Map) continue;
          add(
            '${e['at']}'.replaceFirst('T', ' ').split('.').first,
            '${e['result']} (نوافذ ${e['windows'] ?? '-'}، '
            'ظاهرة ${e['visible'] ?? '-'}، آبل ${e['apple'] ?? '-'})',
          );
        }
      }
    }
  } catch (e) {
    add('آخر إشعارات وصلت للجهاز', 'تعذّر القراءة: $e');
  }
  return rows;
}
