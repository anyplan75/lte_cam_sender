import 'package:flutter_test/flutter_test.dart';
import 'package:lte_cam_sender/main.dart';

void main() {
  testWidgets('연결 화면 제목', (tester) async {
    await tester.pumpWidget(const LteCamSenderApp());
    expect(find.textContaining('QR'), findsWidgets);
  });
}
