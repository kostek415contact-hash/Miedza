import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/core/store.dart';

void main() {
  test('records are decoded once and again after any write', () {
    final store = Store.memory()..put('parcel', 'a', {'number': '1'});
    final first = store.all('parcel');
    expect(identical(store.all('parcel'), first), isTrue);
    expect(() => first['a']!['number'] = '9', throwsUnsupportedError);
    store.put('parcel', 'a', {'number': '2'});
    expect(store.all('parcel')['a']!['number'], '2');
    store.delete('parcel', 'a');
    expect(store.all('parcel'), isEmpty);
  });
}
