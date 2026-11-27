import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Endereço da API Django.
const apiBaseUrl = 'https://integrador-web-s4-production.up.railway.app/api';

/// Erro de login/cadastro com uma mensagem pronta para mostrar ao usuário.
class AuthFalha implements Exception {
  AuthFalha(this.mensagem);

  final String mensagem;

  @override
  String toString() => 'AuthFalha($mensagem)';
}

/// Sessão do usuário: guarda o token no aparelho para continuar logado depois
/// de fechar o app. Chame [carregar] uma vez em main(), antes do runApp.
class Sessao {
  Sessao._();

  static const _chaveToken = 'auth_token';
  static const _chaveEsquema = 'auth_esquema';
  static const _chaveEmail = 'auth_email';

  static String? _token;
  static String _esquema = 'Token';
  static String? _email;

  static bool get logado => _token != null && _token!.isNotEmpty;
  static String? get email => _email;

  /// Nome para a saudação: a parte do e-mail antes do "@".
  static String get nomeExibicao {
    final e = _email;
    if (e == null || e.isEmpty) return 'usuário';
    final parte = e.split('@').first.trim();
    return parte.isEmpty ? 'usuário' : parte;
  }

  static Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_chaveToken);
    _esquema = prefs.getString(_chaveEsquema) ?? 'Token';
    _email = prefs.getString(_chaveEmail);
  }

  static Future<void> salvar({
    required String token,
    required String esquema,
    required String email,
  }) async {
    _token = token;
    _esquema = esquema;
    _email = email;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chaveToken, token);
    await prefs.setString(_chaveEsquema, esquema);
    await prefs.setString(_chaveEmail, email);
  }

  static Future<void> sair() async {
    _token = null;
    _email = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chaveToken);
    await prefs.remove(_chaveEsquema);
    await prefs.remove(_chaveEmail);
  }

  /// Cabeçalhos para qualquer chamada à API (com o token, se estiver logado).
  static Map<String, String> cabecalhos({bool json = false}) => {
        'Accept': 'application/json',
        if (json) 'Content-Type': 'application/json',
        if (logado) 'Authorization': '$_esquema $_token',
      };
}

class AuthService {
  const AuthService();

  /// Entra com e-mail e senha. Guarda o token na [Sessao].
  Future<void> login({required String email, required String senha}) async {
    final corpo = await _post('/usuarios/login/', {
      'email': email.trim(),
      'password': senha,
    });
    final credencial = _extrairToken(corpo);
    if (credencial == null) {
      throw AuthFalha('O servidor não devolveu o token de acesso.');
    }
    await Sessao.salvar(
      token: credencial.token,
      esquema: credencial.esquema,
      email: email.trim(),
    );
  }

  /// Cria a conta. Se a API já devolver o token, entra direto; se não, faz o
  /// login em seguida com os mesmos dados.
  ///
  /// [extras] leva campos a mais que o cadastro peça (ex.: {'nome': 'Ana'}).
  Future<void> cadastrar({
    required String email,
    required String senha,
    Map<String, dynamic> extras = const {},
  }) async {
    final corpo = await _post('/usuarios/cadastrar/', {
      'email': email.trim(),
      'password': senha,
      ...extras,
    });

    final credencial = _extrairToken(corpo);
    if (credencial != null) {
      await Sessao.salvar(
        token: credencial.token,
        esquema: credencial.esquema,
        email: email.trim(),
      );
    } else {
      await login(email: email, senha: senha);
    }
  }

  // ------------------------------------------------------------ internos

  Future<Object?> _post(String caminho, Map<String, dynamic> dados) async {
    final http.Response resposta;
    try {
      resposta = await http
          .post(
            Uri.parse('$apiBaseUrl$caminho'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(dados),
          )
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw AuthFalha('O servidor demorou para responder. Tente de novo.');
    } on SocketException {
      throw AuthFalha(
          'Sem conexão com a internet. Verifique a rede e tente de novo.');
    } on http.ClientException {
      throw AuthFalha('Não foi possível falar com o servidor. Tente de novo.');
    }

    Object? corpo;
    try {
      corpo = resposta.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      corpo = null;
    }

    if (resposta.statusCode >= 200 && resposta.statusCode < 300) return corpo;

    if (resposta.statusCode == 401 || resposta.statusCode == 403) {
      throw AuthFalha(
          _primeiraMensagem(corpo) ?? 'E-mail ou senha incorretos.');
    }
    if (resposta.statusCode == 400) {
      throw AuthFalha(
          _primeiraMensagem(corpo) ?? 'Confira os dados informados.');
    }
    if (resposta.statusCode >= 500) {
      throw AuthFalha(
          'O servidor está com problemas. Tente de novo em instantes.');
    }
    throw AuthFalha(
      _primeiraMensagem(corpo) ?? 'Erro inesperado (${resposta.statusCode}).',
    );
  }

  /// O Django REST devolve erros como {"email": ["já existe"]},
  /// {"detail": "..."} ou {"non_field_errors": ["..."]}. Pega o primeiro texto.
  String? _primeiraMensagem(Object? corpo) {
    if (corpo is String && corpo.isNotEmpty) return corpo;
    if (corpo is List && corpo.isNotEmpty)
      return _primeiraMensagem(corpo.first);
    if (corpo is Map) {
      for (final chave in ['detail', 'error', 'erro', 'message', 'mensagem']) {
        final achado = _primeiraMensagem(corpo[chave]);
        if (achado != null) return achado;
      }
      for (final valor in corpo.values) {
        final achado = _primeiraMensagem(valor);
        if (achado != null) return achado;
      }
    }
    return null;
  }

  /// Procura o token na resposta. Se vier em "access" é JWT (Bearer); nos
  /// outros casos usa o esquema "Token" do Django REST. Se o seu backend usar
  /// outra combinação, ajuste aqui.
  ({String token, String esquema})? _extrairToken(Object? corpo) {
    if (corpo is! Map) return null;

    const chaves = {
      'token': 'Token',
      'auth_token': 'Token',
      'key': 'Token',
      'access': 'Bearer',
      'access_token': 'Bearer',
    };
    for (final entrada in chaves.entries) {
      final valor = corpo[entrada.key];
      if (valor is String && valor.isNotEmpty) {
        return (token: valor, esquema: entrada.value);
      }
    }
    // Resposta aninhada: {"data": {...}} ou {"tokens": {...}}
    for (final aninhado in ['data', 'tokens']) {
      final achado = _extrairToken(corpo[aninhado]);
      if (achado != null) return achado;
    }
    return null;
  }
}
