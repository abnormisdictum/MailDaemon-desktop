import 'package:flutter/material.dart';

import 'model.dart';
import 'store.dart';
import 'theme.dart';
import 'ui/home.dart';
import 'window.dart';
import 'ui/signin.dart';
import 'ui/titlebar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  final model = AppModel(store);
  await WindowService(model).init();
  runApp(MailDaemonApp(model: model));
  model.start();
}

class MailDaemonApp extends StatelessWidget {
  const MailDaemonApp({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => MaterialApp(
        title: 'MailDaemon',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(model.accent, Brightness.light),
        darkTheme: buildTheme(model.accent, Brightness.dark),
        themeMode: themeModeOf(model.themeMode),
        builder: (context, child) => customTitleBar
            ? Column(children: [TitleBar(model: model), Expanded(child: child ?? const SizedBox())])
            : (child ?? const SizedBox()),
        home: switch (model.phase) {
          Phase.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
          Phase.signedIn => HomeScreen(model: model),
          _ => SignInScreen(model: model),
        },
      ),
    );
  }
}
