import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.fullName, this.photo});

  final String fullName;
  final Future<Uint8List?>? photo;
  static final _nameSeparator = RegExp(r'\s+');

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = fullName.trim();
    final initials = name.isEmpty
        ? ''
        : name
              .split(_nameSeparator)
              .take(2)
              .map((word) => word.characters.first)
              .join()
              .toUpperCase();

    return ExcludeSemantics(
      child: FutureBuilder<Uint8List?>(
        future: photo,
        builder: (context, snapshot) {
          final bytes = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          return CircleAvatar(
            radius: 28,
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            foregroundImage: bytes == null ? null : MemoryImage(bytes),
            onForegroundImageError: bytes == null ? null : (_, _) {},
            child: initials.isEmpty
                ? const Icon(Icons.person_outline_rounded)
                : Text(initials),
          );
        },
      ),
    );
  }
}
