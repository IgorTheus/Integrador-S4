import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:ui' show Color;

import 'package:http/http.dart' as http;
import 'package:integrador_s4/src/services/authService.dart';

/// Endereço da API Django.
const raApiBaseUrl = 'https://integrador-web-s4-production.up.railway.app/api';

/// Status do ativo. Mesmos nomes e cores usados no Dashboard.
enum RaStatus {
  disponivel('Disponível', Color(0xFF8BC48A)),
  manutencao('Manutenção', Color(0xFF4A7FD9)),
  indisponivel('Indisponível', Color(0xFFD9534F)),
  pendente('Pendente', Color(0xFFE0A030));

  const RaStatus(this.label, this.cor);

  final String label;
  final Color cor;

  /// A API devolve em maiúsculas e sem acento (ex.: "INDISPONIVEL").
  static RaStatus fromApi(String? valor) {
    switch (valor?.toLowerCase()) {
      case 'manutencao':
      case 'manutenção':
        return RaStatus.manutencao;
      case 'indisponivel':
      case 'indisponível':
        return RaStatus.indisponivel;
      case 'pendente':
        return RaStatus.pendente;
      default:
        return RaStatus.disponivel;
    }
  }
}

/// Informações lidas do QR Code, separadas pelo caractere "-", nesta ordem:
///
///   patrimonio - nome - descricao - categoria - laboratorio
///
/// Exemplo: "M1B111 - Mesa 1 - Mesa 1 da sala B111 - Mobiliário - B111"
///
/// Campos vazios no meio mantêm a posição ("M1B111 - Mesa 1 - - - B111"
/// deixa descrição e categoria vazias).
class RaQrDados {
  const RaQrDados({required this.textoBruto, required this.campos});

  const RaQrDados.vazio()
      : textoBruto = '',
        campos = const [];

  /// Caractere que separa as informações dentro do QR Code. Se o texto dos
  /// campos puder ter hífen (ex.: "Sala B-111"), troque por ' - ' (com
  /// espaços).
  static const separador = '-';

  /// Texto exatamente como veio do QR Code.
  final String textoBruto;

  /// Cada informação separada e sem espaços nas pontas. Os vazios do fim são
  /// descartados; os do meio ficam, para não deslocar as posições.
  final List<String> campos;

  factory RaQrDados.deTexto(String texto) {
    final campos = texto.split(separador).map((p) => p.trim()).toList();
    while (campos.isNotEmpty && campos.last.isEmpty) {
      campos.removeLast();
    }
    return RaQrDados(textoBruto: texto, campos: campos);
  }

  String _campo(int posicao) => campos.length > posicao ? campos[posicao] : '';

  String get patrimonio => _campo(0);
  String get nome => _campo(1);
  String get descricao => _campo(2);
  String get categoria => _campo(3);
  String get laboratorio => _campo(4);

  /// Do 6º campo em diante.
  List<String> get extras => campos.length > 5 ? campos.sublist(5) : const [];

  /// Só dá para cadastrar um ativo novo com pelo menos patrimônio e nome.
  bool get podeCadastrar => patrimonio.isNotEmpty && nome.isNotEmpty;

  /// Formato para enviar/salvar no banco.
  Map<String, dynamic> toJson() => {
        'texto_bruto': textoBruto,
        'patrimonio': patrimonio,
        'nome': nome,
        'descricao': descricao,
        'categoria': categoria,
        'laboratorio': laboratorio,
        'extras': extras,
      };
}

/// Dados de um ativo, como a API entrega.
class RaAsset {
  const RaAsset({
    required this.codigo,
    required this.patrimonio,
    required this.nome,
    required this.descricao,
    required this.laboratorio,
    required this.status,
    this.id,
    this.categoria = '',
    this.dados = const RaQrDados.vazio(),
    this.recemCadastrado = false,
  });

  final int? id;

  /// Texto lido do QR Code.
  final String codigo;
  final String patrimonio;
  final String nome;
  final String descricao;

  /// Vazio quando o ativo não está ligado a nenhum laboratório.
  final String laboratorio;
  final String categoria;
  final RaStatus status;

  /// Informações do QR Code já separadas.
  final RaQrDados dados;

  /// true quando o ativo não existia e foi cadastrado agora, por este scan.
  final bool recemCadastrado;

  factory RaAsset.fromJson(
    Map<String, dynamic> json, {
    required String codigo,
    bool recemCadastrado = false,
    String laboratorioDoQr = '',
    String categoriaDoQr = '',
  }) {
    return RaAsset(
      id: json['id'] as int?,
      codigo: codigo,
      patrimonio: (json['patrimonio'] ?? '').toString(),
      nome: (json['nome'] ?? '').toString(),
      descricao: (json['descricao'] ?? '').toString(),
      laboratorio: _nomeRelacionado(json['laboratorio'], 'Laboratório',
          nomeDoQr: laboratorioDoQr),
      categoria: _nomeRelacionado(json['categoria'], 'Categoria',
          nomeDoQr: categoriaDoQr),
      status: RaStatus.fromApi(json['status'] as String?),
      dados: RaQrDados.deTexto(codigo),
      recemCadastrado: recemCadastrado,
    );
  }

  /// `laboratorio` e `categoria` podem vir nulos, como id numérico ou como
  /// objeto. Devolve um texto para mostrar (ou vazio). Quando vem só o id e
  /// o QR Code trazia o nome, mostra o nome.
  static String _nomeRelacionado(Object? valor, String prefixo,
      {String nomeDoQr = ''}) {
    if (valor == null) return '';
    if (valor is Map) {
      return (valor['nome'] ?? '$prefixo ${valor['id']}').toString();
    }
    if (valor is int) return nomeDoQr.isNotEmpty ? nomeDoQr : '$prefixo $valor';
    return valor.toString();
  }
}

/// O QR Code não corresponde a nenhum patrimônio cadastrado (e não tem dados
/// suficientes para cadastrar um novo).
class RaAtivoNaoEncontrado implements Exception {
  RaAtivoNaoEncontrado(this.codigo);

  final String codigo;

  @override
  String toString() => 'RaAtivoNaoEncontrado($codigo)';
}

/// Sem internet, servidor fora do ar, recusa do servidor ou resposta
/// inesperada.
class RaFalhaDeRede implements Exception {
  RaFalhaDeRede(this.mensagem);

  final String mensagem;

  @override
  String toString() => 'RaFalhaDeRede($mensagem)';
}

/// Consulta um ativo pelo texto do QR Code e, se ele não existir, cadastra.
class RaAssetService {
  const RaAssetService();

  Future<RaAsset> buscarPorCodigo(String codigo) async {
    final limpo = codigo.trim();
    if (limpo.isEmpty) throw RaAtivoNaoEncontrado(codigo);

    final dados = RaQrDados.deTexto(limpo);
    // Aceita o QR Code ser só o patrimônio ou "patrimônio - outras coisas".
    final consulta = dados.patrimonio.isNotEmpty ? dados.patrimonio : limpo;

    final existente = await _buscar(limpo, consulta);
    if (existente != null) return existente;

    // Não existe: cadastra automaticamente com os dados do QR Code.
    if (dados.podeCadastrar) return _cadastrar(limpo, dados);

    throw RaAtivoNaoEncontrado(limpo);
  }

  // ----------------------------------------------------------------- GET

  Future<RaAsset?> _buscar(String codigo, String consulta) async {
    final candidatos = {codigo.toLowerCase(), consulta.toLowerCase()};
    final uri = Uri.parse('$raApiBaseUrl/ativo/')
        .replace(queryParameters: {'patrimonio': consulta});

    final resposta = await _chamar(
      () => http.get(uri, headers: Sessao.cabecalhos()),
    );

    if (resposta.statusCode == 404) return null;
    if (resposta.statusCode == 401 || resposta.statusCode == 403) {
      throw RaFalhaDeRede('Sua sessão expirou. Entre novamente no app.');
    }
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw RaFalhaDeRede(
          'O servidor respondeu com erro (${resposta.statusCode}).');
    }

    for (final item in _lista(_decodificar(resposta))) {
      if (item is! Map<String, dynamic>) continue;
      final patrimonio =
          (item['patrimonio'] ?? '').toString().trim().toLowerCase();
      // Confere aqui também, caso o servidor ignore o filtro e mande tudo.
      if (candidatos.contains(patrimonio)) {
        return RaAsset.fromJson(item, codigo: codigo);
      }
    }
    return null;
  }

  // ---------------------------------------------------------------- POST

  Future<RaAsset> _cadastrar(String codigo, RaQrDados dados) async {
    // laboratorio e categoria são ligações por id na API: aceita o número
    // direto ou procura o nome na lista. Se não achar, vai sem a ligação.
    final laboratorioId = await _resolverId('laboratorio', dados.laboratorio);
    final categoriaId = await _resolverId('categoria', dados.categoria);

    final envio = <String, dynamic>{
      'patrimonio': dados.patrimonio,
      'nome': dados.nome,
      if (dados.descricao.isNotEmpty) 'descricao': dados.descricao,
      if (categoriaId != null) 'categoria': categoriaId,
      if (laboratorioId != null) 'laboratorio': laboratorioId,
    };

    final resposta = await _chamar(
      () => http.post(
        Uri.parse('$raApiBaseUrl/ativo/'),
        headers: Sessao.cabecalhos(json: true),
        body: jsonEncode(envio),
      ),
      segundos: 20,
    );

    if (resposta.statusCode == 401 || resposta.statusCode == 403) {
      throw RaFalhaDeRede(
          'Você não tem permissão para cadastrar ativos. Entre novamente no app.');
    }
    if (resposta.statusCode == 400) {
      final motivo = _primeiraMensagem(_decodificarOuNulo(resposta));
      throw RaFalhaDeRede(
          'O servidor recusou o cadastro do ativo${motivo != null ? ': $motivo' : '.'}');
    }
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw RaFalhaDeRede(
          'Não foi possível cadastrar o ativo (${resposta.statusCode}).');
    }

    final corpo = _decodificarOuNulo(resposta);
    if (corpo is Map<String, dynamic>) {
      return RaAsset.fromJson(
        corpo,
        codigo: codigo,
        recemCadastrado: true,
        laboratorioDoQr: dados.laboratorio,
        categoriaDoQr: dados.categoria,
      );
    }

    // A API cadastrou mas não devolveu o objeto: mostra o que foi enviado.
    return RaAsset(
      codigo: codigo,
      patrimonio: dados.patrimonio,
      nome: dados.nome,
      descricao: dados.descricao,
      laboratorio: dados.laboratorio,
      categoria: dados.categoria,
      status: RaStatus.disponivel,
      dados: dados,
      recemCadastrado: true,
    );
  }

  /// Número vira id direto; texto é procurado pelo "nome" na lista do
  /// recurso (/laboratorio/ ou /categoria/). Devolve null se não achar.
  Future<int?> _resolverId(String recurso, String texto) async {
    final t = texto.trim();
    if (t.isEmpty) return null;

    final numero = int.tryParse(t);
    if (numero != null) return numero;

    try {
      final resposta = await _chamar(
        () => http.get(
          Uri.parse('$raApiBaseUrl/$recurso/'),
          headers: Sessao.cabecalhos(),
        ),
        segundos: 10,
      );
      if (resposta.statusCode != 200) return null;

      for (final item in _lista(_decodificarOuNulo(resposta))) {
        if (item is! Map) continue;
        final nome = (item['nome'] ?? '').toString().trim().toLowerCase();
        final id = item['id'];
        if (nome == t.toLowerCase() && id is int) return id;
      }
    } on RaFalhaDeRede {
      // Sem a ligação o ativo ainda pode ser cadastrado.
      return null;
    }
    return null;
  }

  // ------------------------------------------------------------ internos

  /// Faz a chamada e converte falhas de rede em [RaFalhaDeRede].
  Future<http.Response> _chamar(
    Future<http.Response> Function() pedido, {
    int segundos = 15,
  }) async {
    try {
      return await pedido().timeout(Duration(seconds: segundos));
    } on TimeoutException {
      throw RaFalhaDeRede('O servidor demorou para responder. Tente de novo.');
    } on SocketException {
      throw RaFalhaDeRede(
          'Sem conexão com a internet. Verifique a rede e tente de novo.');
    } on http.ClientException {
      throw RaFalhaDeRede(
          'Não foi possível falar com o servidor. Tente de novo.');
    }
  }

  Object? _decodificar(http.Response resposta) {
    try {
      return jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      throw RaFalhaDeRede('Resposta inesperada do servidor.');
    }
  }

  Object? _decodificarOuNulo(http.Response resposta) {
    if (resposta.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  /// A API devolve uma lista simples; aceita também { "results": [...] }.
  List<dynamic> _lista(Object? corpo) {
    if (corpo is List) return corpo;
    if (corpo is Map && corpo['results'] is List) {
      return corpo['results'] as List;
    }
    return const [];
  }

  /// O Django REST devolve erros como {"patrimonio": ["já existe"]} ou
  /// {"detail": "..."}. Pega o primeiro texto.
  String? _primeiraMensagem(Object? corpo) {
    if (corpo is String && corpo.isNotEmpty) return corpo;
    if (corpo is List && corpo.isNotEmpty) return _primeiraMensagem(corpo.first);
    if (corpo is Map) {
      for (final chave in ['detail', 'error', 'erro', 'message', 'mensagem']) {
        final achado = _primeiraMensagem(corpo[chave]);
        if (achado != null) return achado;
      }
      for (final entrada in corpo.entries) {
        final achado = _primeiraMensagem(entrada.value);
        if (achado != null) return '${entrada.key}: $achado';
      }
    }
    return null;
  }
}