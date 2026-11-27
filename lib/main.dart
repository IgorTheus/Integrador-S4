import 'package:flutter/material.dart';
import 'src/services/authService.dart';
import 'src/ui/widgets/home/home_screen.dart';
import 'src/ui/widgets/login/loginScreen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Sessao.carregar(); // lê o token guardado no aparelho
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Montserrat'),
      // Já logado: abre direto na Home. Senão, na tela de login.
      home: Sessao.logado ? const HomeScreen() : const LoginScreen(),
    );
  }
}
