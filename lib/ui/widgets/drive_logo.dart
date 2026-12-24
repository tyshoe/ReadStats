import 'package:flutter/material.dart';

/// Google Drive's own mark, on no background of its own, at the size the
/// other apps' logos (Goodreads, Bookmory) are drawn — the Material icon if
/// the asset is missing.
class DriveLogo extends StatelessWidget {
  static const asset = 'assets/icon/google_drive.png';

  final double size;

  const DriveLogo({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        excludeFromSemantics: true,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Icon(Icons.add_to_drive, size: size),
      );
}
