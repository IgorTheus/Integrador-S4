import 'package:flutter/material.dart';
import 'package:integrador_s4/src/services/authService.dart';
import 'package:integrador_s4/src/ui/widgets/home/home_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _carregando = false;
  String? _erro;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _cadastrar() async {
    if (_carregando) return;

    final email = _emailController.text.trim();
    final senha = _passwordController.text;
    final confirmacao = _confirmController.text;

    if (email.isEmpty || senha.isEmpty || confirmacao.isEmpty) {
      setState(() => _erro = 'Preencha todos os campos.');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _erro = 'Informe um e-mail válido.');
      return;
    }
    if (senha != confirmacao) {
      setState(() => _erro = 'As senhas não são iguais.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      await const AuthService().cadastrar(email: email, senha: senha);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (_) => false,
      );
    } on AuthFalha catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  void _voltarParaLogin() => Navigator.pop(context);

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.black38, fontSize: 13),
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF7F8F7),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: Color(0xFF4CAF7D), width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Image.asset(
                      'assets/logo.png',
                      width: 100,
                      height: 100,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Center(
                    child: Text(
                      'CADASTRO',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('E-mail:', style: TextStyle(fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enabled: !_carregando,
                    style: const TextStyle(fontSize: 14),
                    decoration: _fieldDecoration('Digite seu e-mail'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Senha:', style: TextStyle(fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    textInputAction: TextInputAction.next,
                    enabled: !_carregando,
                    style: const TextStyle(fontSize: 14),
                    decoration: _fieldDecoration('Crie uma senha'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Confirmar senha:',
                      style: TextStyle(fontSize: 14)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _confirmController,
                    obscureText: true,
                    enabled: !_carregando,
                    onSubmitted: (_) => _cadastrar(),
                    style: const TextStyle(fontSize: 14),
                    decoration: _fieldDecoration('Repita a senha'),
                  ),
                  if (_erro != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _erro!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFD9534F),
                        height: 1.3,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  _BotaoPrincipal(
                    label: 'CADASTRAR',
                    carregando: _carregando,
                    onPressed: _cadastrar,
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: GestureDetector(
                      onTap: _carregando ? null : _voltarParaLogin,
                      child: const Text(
                        'Já tem conta? Logar',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BotaoPrincipal extends StatelessWidget {
  const _BotaoPrincipal({
    required this.label,
    required this.carregando,
    required this.onPressed,
  });

  final String label;
  final bool carregando;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFA9D3BB),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: carregando ? null : onPressed,
        child: SizedBox(
          height: 46,
          width: double.infinity,
          child: Center(
            child: carregando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.black,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
