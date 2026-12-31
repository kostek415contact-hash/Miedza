import 'pl/animals.dart';
import 'pl/assistant.dart';
import 'pl/common.dart';
import 'pl/fields.dart';
import 'pl/guide.dart';
import 'pl/money.dart';
import 'pl/office.dart';
import 'pl/plan.dart';
import 'pl/records.dart';
import 'pl/system.dart';

/// All Polish texts, kept by module. A key given twice does not compile.
const polish = <String, String>{
  ...commonTexts,
  ...fieldsTexts,
  ...planTexts,
  ...recordsTexts,
  ...animalsTexts,
  ...moneyTexts,
  ...officeTexts,
  ...assistantTexts,
  ...guideTexts,
  ...systemTexts,
};
