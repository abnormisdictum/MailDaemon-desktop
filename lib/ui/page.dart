import 'package:flutter/material.dart';

/// The widest a page's content gets. Like the web interface's pages, content
/// stays in a readable column in the middle of the window instead of
/// stretching across the whole screen.
const pageWidth = 900.0;

/// A full page (rules, security, administration, Ask AI) with a back arrow,
/// a title and actions in one centred column.
class AppPage extends StatelessWidget {
  const AppPage({super.key, required this.title, required this.child, this.actions = const [], this.maxWidth = pageWidth, this.below});
  final String title;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;
  final Widget? below; // under the header, such as tabs

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 16, 6),
              child: Row(children: [
                IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 4),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge, overflow: TextOverflow.ellipsis)),
                ...actions,
              ]),
            ),
            if (below != null) below!,
            Expanded(child: child),
          ]),
        ),
      ),
    );
  }
}

/// Centres content in a column of at most [pageWidth] (used inside panes).
class Column900 extends StatelessWidget {
  const Column900({super.key, required this.child, this.maxWidth = pageWidth});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) =>
      Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child));
}
