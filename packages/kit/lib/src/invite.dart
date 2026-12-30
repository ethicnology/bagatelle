import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:qr/qr.dart';

import 'controls.dart';
import 'strings.dart';
import 'theme.dart';

/// The feature supplies the actual capability; the kit never generates one.
final class KitGroupInvite {
  KitGroupInvite(this.link) {
    if (!allowsOrigin(link) || link.fragment.isEmpty) {
      throw const FormatException(
        'Expected an HTTPS, private HTTP or Bagatelle invitation URL with a fragment',
      );
    }
  }

  final Uri link;

  static bool allowsOrigin(Uri uri) =>
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      (uri.scheme == 'https' ||
          (uri.scheme == 'http' && _isLocalHost(uri.host)) ||
          (uri.scheme == 'bagatelle' &&
              uri.host == 'invite' &&
              !uri.hasPort &&
              uri.path.isEmpty &&
              !uri.hasQuery));

  static bool _isLocalHost(String host) {
    if (const {'localhost', '127.0.0.1', '::1', '[::1]'}.contains(host)) {
      return true;
    }
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255 || '$value' != part) {
        return false;
      }
      octets.add(value);
    }
    return octets[0] == 10 ||
        (octets[0] == 192 && octets[1] == 168) ||
        (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) ||
        (octets[0] == 100 && octets[1] >= 64 && octets[1] <= 127);
  }
}

class KitInvitePass extends StatelessWidget {
  const KitInvitePass({
    super.key,
    required this.group,
    required this.invite,
    required this.onCopyLink,
    required this.summary,
    this.onShareSummary,
    this.compact = false,
    this.qrMaxHeight,
    this.beforeActions,
  });

  final String group;
  final KitGroupInvite invite;
  final ValueChanged<Uri> onCopyLink;

  /// Plain-text, capability-free message prepared by the feature.
  final String summary;
  final ValueChanged<String>? onShareSummary;
  final bool compact;
  final double? qrMaxHeight;
  final Widget? beforeActions;

  @override
  Widget build(BuildContext context) {
    final type = KitTheme.typeOf(context);
    final strings = KitTheme.stringsOf(context);
    final ticket = KitTypography(const KitColors(KitBrightness.paper));
    final containsInvite =
        summary.contains(invite.link.fragment) ||
        summary.contains(invite.link.toString());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compact)
          Center(
            child: KitQrCode._(
              invite: invite,
              group: group,
              stretch: true,
              maxHeight: qrMaxHeight,
            ),
          )
        else
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFEFECE4),
                  border: Border.all(color: ticket.colors.ink, width: 1.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Text(
                        group,
                        style: ticket.style(19, weight: 700),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      KitQrCode._(
                        invite: invite,
                        group: group,
                        fallbackStyle: ticket.caption,
                      ),
                      const SizedBox(height: 8),
                      Text(strings.groupInvitation, style: ticket.caption),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? 16 : 0,
            12,
            compact ? 16 : 0,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?beforeActions,
              if (invite.link.scheme == 'http')
                Text(
                  strings.localLinkWarning,
                  style: type.caption,
                  textAlign: TextAlign.center,
                ),
              KitTextControl(
                strings.copyLink,
                onTap: () => onCopyLink(invite.link),
                primary: !compact,
                secondary: compact,
              ),
              if (!containsInvite) ...[
                const SizedBox(height: 16),
                _InviteSummary(summary: summary, onShare: onShareSummary),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _InviteSummary extends StatefulWidget {
  const _InviteSummary({required this.summary, required this.onShare});

  final String summary;
  final ValueChanged<String>? onShare;

  @override
  State<_InviteSummary> createState() => _InviteSummaryState();
}

class _InviteSummaryState extends State<_InviteSummary> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final strings = KitTheme.stringsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KitDisclosureControl(
          strings.textSummaryTitle,
          expanded: _expanded,
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded) ...[
          Text(widget.summary, style: KitTheme.typeOf(context).body),
          if (widget.onShare case final share?) ...[
            const SizedBox(height: 12),
            KitTextControl(
              strings.shareSummary,
              secondary: true,
              onTap: () => share(widget.summary),
            ),
          ],
        ],
      ],
    );
  }
}

/// A QR code only constructible from inside [KitInvitePass].
class KitQrCode extends StatefulWidget {
  const KitQrCode._({
    required this.invite,
    required this.group,
    this.stretch = false,
    this.maxHeight,
    this.fallbackStyle,
  });
  final KitGroupInvite invite;
  final String group;
  final bool stretch;
  final double? maxHeight;
  final TextStyle? fallbackStyle;

  @override
  State<KitQrCode> createState() => _KitQrCodeState();
}

class _KitQrCodeState extends State<KitQrCode> {
  QrImage? _image;

  @override
  void initState() {
    super.initState();
    _encode();
  }

  @override
  void didUpdateWidget(KitQrCode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.invite.link != widget.invite.link) _encode();
  }

  void _encode() {
    try {
      _image = QrImage(
        QrCode(payload: QrPayload.fromString(widget.invite.link.toString())),
      );
    } on InputTooLongException {
      _image = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = KitTheme.stringsOf(context);
    final image = _image;
    if (image == null) {
      return Text(
        strings.qrUnavailable,
        style: widget.fallbackStyle ?? KitTheme.typeOf(context).caption,
      );
    }
    final media = MediaQuery.maybeOf(context);
    final scale = media?.devicePixelRatio ?? 1;
    if (widget.stretch) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final viewport = media?.size ?? Size(constraints.maxWidth, 640);
          final width = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : viewport.width;
          final height = math.min(
            width,
            widget.maxHeight ?? viewport.shortestSide,
          );
          if ((height * scale).floor() < image.moduleCount + 8) {
            return Text(strings.qrUnavailable);
          }
          final phonePortrait =
              viewport.width < 600 && viewport.height >= viewport.width;
          return _paintQr(
            strings,
            image,
            scale,
            width: phonePortrait ? width : height,
            height: height,
          );
        },
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 248),
      child: AspectRatio(
        aspectRatio: 1,
        child: _paintQr(strings, image, scale),
      ),
    );
  }

  Widget _paintQr(
    KitStrings strings,
    QrImage image,
    double scale, {
    double? width,
    double? height,
  }) {
    return Semantics(
      image: true,
      label: strings.qrSemanticLabel(widget.group),
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(painter: _InviteQrPainter(image, scale)),
      ),
    );
  }
}

class _InviteQrPainter extends CustomPainter {
  const _InviteQrPainter(this.image, this.scale);
  final QrImage image;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final countWithQuietZone = image.moduleCount + 8;
    final available = math.min(size.width, size.height);
    final integerPixels = (available * scale / countWithQuietZone).floor();
    if (integerPixels < 1) return;
    final pitch = integerPixels / scale;
    final side = pitch * countWithQuietZone;
    double origin(double extent) =>
        ((extent - side) * scale / 2).floor() / scale + 4 * pitch;
    final paint = Paint()
      ..isAntiAlias = false
      ..color = const Color(0xFFEFECE4);
    canvas.drawRect(Offset.zero & size, paint);
    paint.color = const Color(0xFF000000);
    for (var row = 0; row < image.moduleCount; row++) {
      for (var col = 0; col < image.moduleCount; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              origin(size.width) + col * pitch,
              origin(size.height) + row * pitch,
              pitch,
              pitch,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_InviteQrPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.scale != scale;
}
