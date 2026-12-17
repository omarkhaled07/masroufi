import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import 'model.dart';

/// The name to show for a category: the app's own seed name follows the
/// phone's language, a name he typed is shown exactly as typed.
String categoryName(Category c, S s) =>
    c.seeded ? s.t('seed_${c.id}') : c.name;

const Map<String, List<String>> _t = {
  // key: [arabic, english]
  'appName': ['Masroufi', 'Masroufi'],
  'salary': ['المرتب', 'Salary'],
  'allocated': ['المخصص', 'Budgeted'],
  'spent': ['المصروف', 'Spent'],
  'remaining': ['المتبقي', 'Left'],
  'carried': ['مرحّل', 'carried'],
  'available': ['المتاح', 'Available'],
  'addExpense': ['مصروف جديد', 'New expense'],
  'category': ['البند', 'Category'],
  'amount': ['المبلغ', 'Amount'],
  'note': ['ملاحظة', 'Note'],
  'noteOptional': ['ملاحظة (اختياري)', 'Note (optional)'],
  'save': ['حفظ', 'Save'],
  'cancel': ['إلغاء', 'Cancel'],
  'delete': ['حذف', 'Delete'],
  'edit': ['تعديل', 'Edit'],
  'categories': ['البنود', 'Categories'],
  'newCategory': ['بند جديد', 'New category'],
  'name': ['الاسم', 'Name'],
  'monthlyAmount': ['المبلغ الشهري', 'Monthly amount'],
  'settings': ['الإعدادات', 'Settings'],
  'salaryForMonth': ['مرتب الشهر', 'Salary this month'],
  'expenses': ['المصاريف', 'Expenses'],
  'noExpenses': ['مفيش مصاريف الشهر ده', 'No expenses this month'],
  'noCategories': ['ضيف بند الأول', 'Add a category first'],
  'pickCategory': ['اختار البند', 'Pick a category'],
  'invalidAmount': ['اكتب مبلغ أكبر من صفر', 'Enter an amount above zero'],
  'date': ['التاريخ', 'Date'],
  'today': ['النهاردة', 'Today'],
  'thisMonth': ['الشهر ده', 'This month'],
  'deleteCategoryTitle': ['حذف البند؟', 'Delete category?'],
  'deleteCategoryBody': [
    'البند هيختفي من الشهور الجاية. المصاريف القديمة بتاعته هتفضل محفوظة.',
    'It disappears from future months. Its past expenses stay recorded.',
  ],
  'deleteExpenseTitle': ['حذف المصروف؟', 'Delete expense?'],
  'overspent': ['زيادة', 'over'],
  'localOnly': [
    'البيانات محفوظة على التليفون بس. مفيش حساب ومفيش إنترنت.',
    'Data stays on this phone. No account, no internet.',
  ],
  'widgetHint': [
    'ضيف الودجت من شاشة التليفون الرئيسية: اضغط مطول على الشاشة، ودجت، ومصروفي.',
    'Add the widget from your home screen: long-press the screen, Widgets, Masroufi.',
  ],
  'ofBudget': ['من', 'of'],
  'setSalary': ['حدد مرتب الشهر', 'Set the month salary'],
  'carriedFromPrev': ['مرحّل من الشهر اللي فات', 'Carried from last month'],
  'firstMonth': ['أول شهر، مفيش ترحيل', 'First month, nothing carried'],
  'saved': ['اتحفظ', 'Saved'],
  'seed_food': ['أكل', 'Food'],
  'seed_transport': ['مواصلات', 'Transport'],
  'seed_bills': ['فواتير', 'Bills'],
  'seed_rent': ['إيجار', 'Rent'],
  'seed_personal': ['شخصي', 'Personal'],
  'seed_emergency': ['طوارئ', 'Emergency'],
  'signInTitle': ['سجل دخول عشان تتزامن الميزانية', 'Sign in to sync the budget'],
  'email': ['البريد الإلكتروني', 'Email'],
  'password': ['كلمة السر', 'Password'],
  'signIn': ['دخول', 'Sign in'],
  'createAccount': ['إنشاء حساب', 'Create account'],
  'haveAccount': ['عندي حساب بالفعل', 'I already have an account'],
  'needAccount': ['معنديش حساب، أنشئ واحد', 'No account, create one'],
  'householdTitle': ['ميزانية البيت', 'The household budget'],
  'householdBody': [
    'اعمل ميزانية جديدة، أو ادخل بكود الميزانية اللي الطرف التاني بعتهولك.',
    'Start a new budget, or join with the code the other person sent you.',
  ],
  'createHousehold': ['اعمل ميزانية جديدة', 'Start a new budget'],
  'joinCode': ['كود الميزانية', 'Budget code'],
  'join': ['انضم', 'Join'],
  'shareCode': ['ابعت الكود ده للطرف التاني عشان ينضم', 'Send this code to the other person to join'],
  'signOut': ['تسجيل خروج', 'Sign out'],
  'householdReady': ['جاري فتح الميزانية', 'Opening the budget'],
  'items': ['بنود', 'Items'],
  'itemsHint': ['بنود', 'items'],
  'noItems': ['مفيش بنود جوه البند ده', 'No items inside this category yet'],
  'addItem': ['بند جديد', 'New item'],
  'itemName': ['اسم البند', 'Item name'],
  'itemAmount': ['المبلغ', 'Amount'],
  'unallocated': ['غير موزع', 'Unallocated'],
  'overAllocated': ['زيادة في التوزيع', 'Over-allocated'],
  'copyLastMonth': ['انسخ توزيع الشهر اللي فات', 'Copy last month split'],
  'noItem': ['بدون بند', 'No item'],
  'item': ['البند الفرعي', 'Item'],
  'itemSpent': ['المصروف', 'Spent'],
  'itemLeft': ['الباقي', 'Left'],
  'untagged': ['على البند نفسه', 'On the category'],
  'synced': ['متزامن', 'Synced'],
  'localOnlyMode': ['على التليفون بس', 'This phone only'],
  'periodStart': ['الشهر يبدأ يوم', 'Month starts on'],
  'periodStartHint': [
    'من اليوم ده لحد اليوم اللي قبله في الشهر اللي بعده. بيتطبق على كل الشهور، وعلى الموبايلين.',
    'From this day to the day before it next month. Applies to every period, on both phones.',
  ],
  'periodNow': ['الشهر الحالي', 'This period'],
  'budgets': ['الميزانيات', 'Budgets'],
  'saving': ['محوش', 'Set aside'],
  'savingThisMonth': ['محوش الشهر', 'Set aside this period'],
  'savingTotal': ['إجمالي المحوش', 'Set aside so far'],
  'savingHint': [
    'مبلغ بتحوشه كل شهر، منفصل عن ميزانية الشهر. مش بيتخصم من المرتب ومش داخل في البنود ولا في الترحيل.',
    'An amount you put away each month, separate from the period budget. It is not taken off the salary, and it is not part of the categories or the carry-over.',
  ],
  'savingEmpty': ['مفيش مبلغ محوش', 'Nothing set aside yet'],
  'clear': ['مسح', 'Clear'],
  'savingAmount': ['المبلغ المحوش', 'Amount set aside'],
  'language': ['اللغة', 'Language'],
  'langSystem': ['حسب التليفون', 'Follow the phone'],
  'languageHint': [
    'بيتطبق على التطبيق على التليفون ده بس، ومش بيغير أي بيانات.',
    'Applies to this phone only. It does not change any of your data.',
  ],
  'newBudget': ['ميزانية جديدة', 'New budget'],
  'budgetName': ['اسم الميزانية', 'Budget name'],
  'renameBudget': ['تغيير الاسم', 'Rename'],
  'deleteBudget': ['حذف الميزانية', 'Delete budget'],
  'deleteBudgetBody': [
    'هتتشال من حسابك إنت بس. باقي الميزانيات مش هتتأثر، ولو حد تاني فيها هيفضل عنده.',
    'It is removed from your account only. Your other budgets are untouched, and anyone else in it keeps it.',
  ],
  'joinBudget': ['انضم بكود ميزانية', 'Join with a code'],
  'joinBudgetBody': [
    'اكتب الكود اللي الطرف التاني بعتهولك، والميزانية هتظهر في القائمة.',
    'Enter the code the other person sent you and the budget appears in the list.',
  ],
  'lastBudget': [
    'لازم تفضل ميزانية واحدة على الأقل',
    'At least one budget has to stay',
  ],
  'badCode': ['الكود مش صح', 'That code did not work'],
  'budgetPrivate': [
    'لوحدك لحد ما تبعت الكود من الإعدادات',
    'Just you until you share the code from Settings',
  ],
};

const List<String> _arMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

const List<String> _enMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class S {
  const S(this.isArabic);

  final bool isArabic;

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'ar');

  static S forCode(String code) => S(code == 'ar');

  String t(String key) {
    final pair = _t[key];
    if (pair == null) return key;
    return isArabic ? pair[0] : pair[1];
  }

  String monthLabel(String key) {
    final parts = key.split('-');
    final m = int.parse(parts[1]);
    final y = parts[0];
    return isArabic ? '${_arMonths[m - 1]} $y' : '${_enMonths[m - 1]} $y';
  }

  /// What a period is called on screen. A calendar month keeps the old label;
  /// a period with its own start day shows the real dates it covers, so there
  /// is never a question of which days are being counted.
  String periodLabel(String key, int startDay) {
    if (clampStartDay(startDay) <= 1) return monthLabel(key);
    final start = periodStartDate(key, startDay);
    final end = periodEndDate(key, startDay);
    final months = isArabic ? _arMonths : _enMonths;
    final a = '${start.day} ${months[start.month - 1]}';
    final b = '${end.day} ${months[end.month - 1]}';
    if (start.year == end.year) return '$a \u2013 $b ${end.year}';
    return '$a ${start.year} \u2013 $b ${end.year}';
  }

  String currency() => isArabic ? 'ج.م' : 'EGP';
}

/// The name a brand new budget gets. His own budgets are never renamed: this
/// only decides what a fresh one is called, in whatever language the app is
/// showing at the time.
String defaultBudgetNameFor({required String mode, required bool phoneIsEnglish}) {
  final arabic = mode == 'ar' || (mode != 'en' && !phoneIsEnglish);
  return arabic ? 'بيتنا' : 'Home';
}
