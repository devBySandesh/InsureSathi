import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:insure_sathi/features/profile/profile_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'a cropped photo previews locally and only saves on confirmation',
    (tester) async {
      final photo = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aD1sAAAAASUVORK5CYII=',
      );
      var cancelCrop = true;
      var failSave = true;
      final savedPhotos = <Uint8List?>[];

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            fullName: 'Test Advisor',
            phone: '',
            email: 'test@example.com',
            pickAndCropPhoto: () async => cancelCrop ? null : photo,
            onSave: ({fullName, phone, photo}) async {
              expect(fullName, isNull);
              expect(phone, isNull);
              savedPhotos.add(photo);
              if (failSave) throw StateError('Test upload failure');
            },
          ),
        ),
      );

      final save = find.widgetWithText(FilledButton, 'Save changes');
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(savedPhotos, isEmpty);

      cancelCrop = false;
      await tester.tap(find.text('Add photo'));
      await tester.pumpAndSettle();
      final preview = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
      expect((preview.foregroundImage! as MemoryImage).bytes, same(photo));
      expect(savedPhotos, isEmpty);

      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save your profile. Try again.'),
        findsOneWidget,
      );

      failSave = false;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(savedPhotos, [photo, photo]);
      expect(find.text('Profile updated.'), findsOneWidget);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
    },
  );
}
