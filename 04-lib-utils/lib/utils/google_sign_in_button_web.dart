import 'package:flutter/widgets.dart';
import 'package:google_identity_services_web/id.dart' as id;
import 'package:web/web.dart' as web;

/// Official Google button with a real hit target.
///
/// The plugin's own button starts at 1×1 and grows later. Inside a dialog
/// that box never lines up with the picture of the button, so Safari shows
/// it and then drops the tap. A fixed 280×44 view matches the rendered button.
Widget buildGoogleSignInButton({double width = 280}) {
  final buttonWidth = width.clamp(240.0, 400.0);
  return SizedBox(
    width: buttonWidth,
    height: 44,
    child: HtmlElementView.fromTagName(
      tagName: 'div',
      onElementCreated: (element) => _mountGoogleButton(element, buttonWidth),
    ),
  );
}

void _mountGoogleButton(Object element, double width) {
  final el = element as web.HTMLElement;
  final px = width.round();
  el.style
    ..width = '${px}px'
    ..height = '44px'
    ..display = 'flex'
    ..alignItems = 'center'
    ..justifyContent = 'center'
    ..pointerEvents = 'auto';
  id.id.renderButton(
    el,
    id.GsiButtonConfiguration(
      type: id.ButtonType.standard,
      theme: id.ButtonTheme.outline,
      size: id.ButtonSize.large,
      text: id.ButtonText.continue_with,
      shape: id.ButtonShape.rectangular,
      logo_alignment: id.ButtonLogoAlignment.left,
      width: width,
    ),
  );
}
