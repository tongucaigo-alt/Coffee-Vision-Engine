import 'package:flutter/material.dart';
import 'atlas_button_artwork.dart';

/// Page states sit above their scaffold theme, so their overlays opt in too.
Future<T?> showAtlasDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: (context) => AtlasAlignedButtons(child: builder(context)),
);

Future<T?> showAtlasBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  Color? backgroundColor,
  Clip? clipBehavior,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  backgroundColor: backgroundColor,
  clipBehavior: clipBehavior,
  builder: (context) => AtlasAlignedButtons(child: builder(context)),
);

/// Opt in per route, so the Moon routes retain their existing button layout.
Widget atlasScaffold({
  Key? key,
  PreferredSizeWidget? appBar,
  Widget? body,
  Widget? bottomNavigationBar,
  Widget? floatingActionButton,
  FloatingActionButtonLocation? floatingActionButtonLocation,
  Widget? bottomSheet,
  Color? backgroundColor,
  bool? resizeToAvoidBottomInset,
  bool extendBody = false,
  bool extendBodyBehindAppBar = false,
  bool alignButtons = true,
}) => AtlasAlignedButtons(
  enabled: alignButtons,
  child: Scaffold(
    key: key,
    appBar: appBar,
    body: body,
    bottomNavigationBar: bottomNavigationBar,
    floatingActionButton: floatingActionButton,
    floatingActionButtonLocation: floatingActionButtonLocation,
    bottomSheet: bottomSheet,
    backgroundColor: backgroundColor,
    resizeToAvoidBottomInset: resizeToAvoidBottomInset,
    extendBody: extendBody,
    extendBodyBehindAppBar: extendBodyBehindAppBar,
  ),
);
