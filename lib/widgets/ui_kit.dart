import 'package:material_ui/material_ui.dart';

import '../data/catalog_helpers.dart';
import '../data/market_data.dart';

const kBg = Color(0xFFFCFCFA);
const kInk = Color(0xFF14211B);
const kGreen = Color(0xFF1E7F4F);
const kMuted = Color(0xFF68737A);

String money(double v) => '\$${v.toStringAsFixed(2)}';

String timeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m ago';
  if (d.inHours < 24) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Page frame: back button, title, max width, clamped text size.
class ScreenFrame extends StatelessWidget {
  const ScreenFrame({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.trailingWidth = 48,
    this.fab,
    this.bottomBar,
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final double trailingWidth;
  final Widget? fab;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.9,
      maxScaleFactor: 1.15,
      child: Scaffold(
        backgroundColor: kBg,
        floatingActionButton: fab,
        bottomNavigationBar: bottomBar,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(
                            Icons.chevron_left,
                            size: 34,
                            color: kInk,
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                title,
                                style: const TextStyle(
                                  color: kInk,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: trailingWidth, child: trailing),
                      ],
                    ),
                  ),
                  Expanded(child: child),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color = Colors.white,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEFEFEA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.bg = const Color(0xFFE2F4E6),
    this.fg = kGreen,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class GreenButton extends StatelessWidget {
  const GreenButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: outlined
          ? OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                shape: const StadiumBorder(),
                side: const BorderSide(color: Color(0xFFCFD8D2)),
              ),
              child: content,
            )
          : FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: kGreen,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              child: content,
            ),
    );
  }
}

/// A product photo, or (when there is no photo) an emoji / an icon on a
/// tinted square. Pass [emojiOnly] to ignore the photo and always show the
/// emoji (used in the catalog screens).
class Thumb extends StatelessWidget {
  const Thumb({
    super.key,
    this.image,
    required this.icon,
    this.emoji,
    this.emojiOnly = false,
    this.size = 56,
    this.tint = kGreen,
  });

  final String? image;
  final IconData icon;
  final String? emoji;
  final bool emojiOnly;
  final double size;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final Widget fallback = emoji != null
        ? Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(emoji!, style: TextStyle(fontSize: size * 0.5)),
            ),
          )
        : Icon(icon, size: size * 0.5, color: tint);
    final hasPhoto = !emojiOnly && image != null && image!.isNotEmpty;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: hasPhoto
          ? Image.asset(
              image!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }
}

/// Item photo from assets, or an emoji that matches the name
/// (🧦 for socks, 🥛 for milk...). Use it for items in lists.
class ItemAvatar extends StatelessWidget {
  const ItemAvatar({super.key, required this.name, this.image, this.size = 56});

  final String name;
  final String? image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(emojiFor(name), style: TextStyle(fontSize: size * 0.7)),
      ),
    );
    final hasImage = image != null && image!.isNotEmpty;
    return SizedBox(
      width: size,
      height: size,
      child: hasImage
          ? Image.asset(
              image!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }
}

class MallLogo extends StatelessWidget {
  const MallLogo(this.mall, {super.key, this.size = 36});

  final String mall;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        mallLogo(mall),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Icon(Icons.storefront_outlined, size: size * 0.8, color: kInk),
      ),
    );
  }
}

/// A one-line text dialog. Returns null if cancelled.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  TextInputType? keyboard,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PromptDialog(
      title: title,
      initial: initial,
      hint: hint,
      keyboard: keyboard,
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.initial,
    required this.hint,
    this.keyboard,
  });

  final String title;
  final String initial;
  final String hint;
  final TextInputType? keyboard;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController _c = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final t = _c.text.trim();
    if (t.length >= 2) Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _c,
        autofocus: true,
        keyboardType: widget.keyboard,
        maxLength: 60,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (_) => _ok(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _ok, child: const Text('OK')),
      ],
    );
  }
}
