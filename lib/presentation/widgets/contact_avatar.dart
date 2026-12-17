import 'package:flutter/material.dart';
import 'package:contacts_manager/core/utils/contact_validators.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.fullName,
    this.imageUrl,
    this.radius = 22,
  });

  final String fullName;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final initials = ContactValidators.safeInitials(fullName);
    final bgColor = _colorFromName(fullName, colorScheme);
    final trimmedUrl = imageUrl?.trim();

    Widget fallback() {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bgColor,
        child: Text(
          initials,
          style: TextStyle(
            color: colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: radius * 0.72,
          ),
        ),
      );
    }

    if (trimmedUrl == null || trimmedUrl.isEmpty) {
      return fallback();
    }

    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: ClipOval(
        child: Image.network(
          trimmedUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return fallback();
          },
        ),
      ),
    );
  }

  Color _colorFromName(String name, ColorScheme scheme) {
    final palette = [
      scheme.primaryContainer,
      scheme.secondaryContainer,
      scheme.tertiaryContainer,
    ];
    final hash = name.runes.fold<int>(0, (acc, r) => acc + r);
    return palette[hash % palette.length];
  }
}
