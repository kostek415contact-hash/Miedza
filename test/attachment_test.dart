import 'package:flutter_test/flutter_test.dart';
import 'package:miedza/data/register_update.dart';

void main() {
  test('finds the files among the links of a page', () {
    const html = '''
<a href="/attachment/en" download>List<br><span>rejestr_sor_ang_20261214.xlsx</span></a>
<a class="file-download" href="/attachment/pl" download>Rejestr
<br><span><span>rejestr_sor_20261214.xlsx</span> 0.42MB</span></a>''';
    final found = findAttachment(html, registerName)!;
    expect(found.url.toString(), 'https://www.gov.pl/attachment/pl');
    expect(found.file, 'rejestr_sor_20261214.xlsx');
    expect(findAttachment(html, usesName), isNull);
  });
}
