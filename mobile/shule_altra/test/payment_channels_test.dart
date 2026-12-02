/// Payment channels: the school's own collection accounts, on the mobile side.
///
/// This is the other half of `scripts/demo-smoke/payment-channels.ts`. Both
/// surfaces read `config/identity.paymentChannels` and both decide which rows
/// may be printed; the fixture below is copied from the web smoke test row for
/// row, and both assert the same four surviving channels. If one parser changes
/// without the other, this test or that one fails — which is the point, because
/// the failure mode otherwise is a wrong account number reaching a parent.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/data/demo_school_store.dart';

/// Rows exactly as the web fixture builds them, including the unusable ones.
final List<Object?> _fixture = <Object?>[
  {
    'kind': 'LIPA_NAMBA',
    'label': 'M-Pesa Lipa Namba',
    'number': '5512345',
    'accountName': 'SHULE ALTRA',
  },
  {'kind': 'CRDB', 'number': '0150 1234 5678', 'accountName': 'SHULE ALTRA'},
  {'kind': 'NMB', 'label': 'NMB Bank', 'accountName': 'SHULE ALTRA'},
  {
    'kind': 'CLICKPESA',
    'label': 'ClickPesa',
    'merchantId': 'M-77120',
    'accountName': 'SHULE ALTRA',
  },
  {
    'kind': 'OTHER',
    'label': 'School office',
    'number': '0754 000 111',
    'accountName': '',
  },
  {
    'kind': 'LIPA_NAMBA',
    'label': 'Duplicate',
    'number': '5512345',
    'accountName': 'SHULE ALTRA',
  },
  {
    'kind': 'bogus',
    'label': 'M-Pesa',
    'number': '0754 999 888',
    'accountName': 'SHULE ALTRA',
  },
  null,
  'not an object',
  {
    'kind': 'CRDB',
    'number': 'x'.padRight(kMaxPaymentNumber + 1, 'x'),
    'accountName': 'SHULE ALTRA',
  },
  {
    'kind': 'NBC',
    'number': '0123 4567 8901',
    'accountName': 'y'.padRight(kMaxPaymentHolder + 1, 'y'),
  },
];

void main() {
  test('keeps exactly the payable, complete rows — same as the web fixture', () {
    final channels = parsePaymentChannels(_fixture);

    expect(channels.length, 4);
    expect(
      channels.map((c) => c.kind).toList(),
      <String>['LIPA_NAMBA', 'CRDB', 'CLICKPESA', 'OTHER'],
      reason: 'order is the school’s, and duplicates/malformed rows are dropped',
    );

    expect(channels[0].label, 'M-Pesa Lipa Namba');
    expect(channels[0].number, '5512345');
    expect(channels[1].label, 'CRDB Bank', reason: 'a missing label falls back to the kind');
    expect(channels[2].merchantId, 'M-77120');
    expect(channels[2].number, isEmpty, reason: 'a merchant channel has no account number');
    expect(channels[3].label, 'M-Pesa', reason: 'an unknown kind keeps the label it was given');
  });

  test('never prints a channel nobody can pay into or check', () {
    for (final channel in parsePaymentChannels(_fixture)) {
      expect(
        channel.number.isNotEmpty || channel.merchantId.isNotEmpty,
        isTrue,
        reason: 'a channel with no number and no merchant id cannot be paid',
      );
      expect(
        channel.accountName.isNotEmpty,
        isTrue,
        reason: 'a parent must be able to check the name before paying',
      );
      expect(kPaymentChannelKinds, contains(channel.kind));
      expect(channel.number.length, lessThanOrEqualTo(kMaxPaymentNumber));
    }
  });

  test('a school with no channels configured yields none, not a guess', () {
    expect(parsePaymentChannels(null), isEmpty);
    expect(parsePaymentChannels('nope'), isEmpty);
    expect(parsePaymentChannels(<Object?>[]), isEmpty);
    expect(SchoolIdentity.fromDocument(<String, dynamic>{}).paymentChannels, isEmpty);
  });

  test('identity parses the document exactly as the web writes it', () {
    final identity = SchoolIdentity.fromDocument(<String, dynamic>{
      'name': 'SHULE ALTRA SECONDARY SCHOOL',
      'paymentChannels': _fixture,
    });

    expect(identity.name, 'SHULE ALTRA SECONDARY SCHOOL');
    expect(identity.paymentChannels.length, 4);
    // The line the fee statement prints, end to end.
    expect(
      identity.paymentChannels.first.printable,
      'M-Pesa Lipa Namba · 5512345 · SHULE ALTRA',
    );
    expect(
      identity.paymentChannels[2].printable,
      'ClickPesa · merchant M-77120 · SHULE ALTRA',
    );
  });

  test('hand-written rows survive: lowercase kinds and holder aliases', () {
    final loose = parsePaymentChannels(<Object?>[
      {'kind': 'nmb', 'number': ' 2210 9876 5432 ', 'holder': 'SHULE ALTRA'},
      {'label': 'Lipa Namba', 'number': '5512345', 'name': 'SHULE ALTRA'},
    ]);

    expect(loose.length, 2);
    expect(loose[0].kind, 'NMB');
    expect(loose[0].number, '2210 9876 5432', reason: 'trimmed, never rewritten');
    expect(loose[1].kind, 'LIPA_NAMBA', reason: 'a label with no kind is still recognised');
  });
}
