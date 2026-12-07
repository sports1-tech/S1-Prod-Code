import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/utils/help_center_content.dart';

void main() {
  String? top(String query) {
    final results = searchHelp(query);
    return results.isEmpty ? null : results.first.id;
  }

  test('FAQ ids are unique and start-here links resolve', () {
    final ids = allHelpFaqs.map((f) => f.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final item in helpStartHere) {
      expect(helpFaqById(item.faqId), isNotNull, reason: item.faqId);
    }
  });

  test('common question chips open the matching answer', () {
    final expected = {
      'How do refunds work?': 'refund-how',
      'Can I withdraw?': 'withdraw-can-i',
      'Tournament cancelled?': 'cancel-tournament',
      'What are the fees?': 'what-fees',
    };
    for (final chip in helpCommonQuestions) {
      expect(top(chip.query), expected[chip.label], reason: chip.label);
    }
  });

  test('ranks the obvious answer first', () {
    expect(top('refund'), 'refund-how');
    expect(top('how do I get my money back'), 'refund-how');
    expect(top('can I withdraw after registering'), 'withdraw-can-i');
    expect(top('steps to withdraw'), 'withdraw-how');
    expect(top('tournament cancelled'), 'cancel-tournament');
    expect(top('what are the fees'), 'what-fees');
    expect(top('payment failed but money deducted'), 'refund-failed-payment');
    expect(top('opponent did not come walkover'), 'cancel-opponent-no-show');
    expect(top('withdraw button not showing'), 'withdraw-missing');
    expect(top('leave the waitlist'), 'withdraw-waitlist');
  });

  test('blank or stop-word-only queries return nothing', () {
    expect(searchHelp(''), isEmpty);
    expect(searchHelp('   '), isEmpty);
    expect(searchHelp('how do I'), isEmpty);
    expect(searchHelp('xylophone quantum'), isEmpty);
  });
}
