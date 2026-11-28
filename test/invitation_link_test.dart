import 'package:flutter_test/flutter_test.dart';
import 'package:pozzo/features/savings_groups/domain/invitation_link.dart';

void main() {
  test('the code of a whole invitation link', () {
    expect(invitationCodeOf(Uri.parse('https://kerolabs.github.io/unirme/?c=as-9j6z')), 'AS9J6Z');
  });

  test('the code when only the path and the query arrive', () {
    expect(invitationCodeOf(Uri.parse('/unirme/?c=JB7K4M')), 'JB7K4M');
  });

  test('other links and links without a code are not invitations', () {
    expect(invitationCodeOf(Uri.parse('https://example.com/unirme/?c=JB7K4M')), isNull);
    expect(invitationCodeOf(Uri.parse('https://kerolabs.github.io/historial/?t=abc')), isNull);
    expect(invitationCodeOf(Uri.parse('/unirme/')), isNull);
  });
}
