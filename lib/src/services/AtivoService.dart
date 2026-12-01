import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;
import 'package:integrador_s4/src/services/authService.dart';
import 'package:integrador_s4/src/ui/widgets/ra/raAssetService.dart';

/// Quantidade de ativos por status (para o Dashboard).
class ResumoStatus {
  const ResumoStatus({
    required this.contagem,
    required this.total,
    required this.filtrouPorData,
  });

  final Map<RaStatus, int> contagem;
  final int total;

  /// false quando o período foi pedido mas a API não informa a data dos
  /// ativos (então os números não foram filtrados).
  final bool filtrouPorData;

  int de(RaStatus status) => contagem[status] ?? 0;
}

/// Lista os ativos cadastrados na API.
class AtivoService {
  const AtivoService();

  /// Campos que a API pode usar para a data do ativo.
  static const _chavesData = [
    'data_cadastro',
    'data_criacao',
    'criado_em',
    'created_at',
    'data',
  ];

  Future<List<RaAsset>> listar() async {
    // As três consultas rodam juntas; as de nomes nunca falham a lista.
    final pedidoAtivos = _get('ativo');
    final pedidoLabs = _nomesPorId('laboratorio');
    final pedidoCats = _nomesPorId('categoria');

    final corpo = await pedidoAtivos;
    final laboratorios = await pedidoLabs;
    final categorias = await pedidoCats;

    final ativos = <RaAsset>[];
    for (final item in _lista(corpo)) {
      if (item is! Map<String, dynamic>) continue;
      final patrimonio = (item['patrimonio'] ?? '').toString();

      ativos.add(RaAsset(
        id: item['id'] as int?,
        codigo: patrimonio,
        patrimonio: patrimonio,
        nome: (item['nome'] ?? '').toString(),
        descricao: (item['descricao'] ?? '').toString(),
        laboratorio: _rotulo(item['laboratorio'], laboratorios, 'Laboratório'),
        categoria: _rotulo(item['categoria'], categorias, 'Categoria'),
        status: RaStatus.fromApi(item['status'] as String?),
      ));
    }

    // Mais recentes primeiro.
    ativos.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
    return ativos;
  }

  /// Conta os ativos por status. [de] e [ate] só filtram se a API trouxer a
  /// data dos ativos; veja [ResumoStatus.filtrouPorData].
  Future<ResumoStatus> resumoPorStatus({DateTime? de, DateTime? ate}) async {
    final itens =
        _lista(await _get('ativo')).whereType<Map<String, dynamic>>().toList();

    final pediuPeriodo = de != null || ate != null;
    final temData = itens.any((item) => _dataDoItem(item) != null);
    final filtrar = pediuPeriodo && temData;

    final inicio = de == null ? null : DateTime(de.year, de.month, de.day);
    final fim = ate == null ? null : DateTime(ate.year, ate.month, ate.day + 1);

    final contagem = <RaStatus, int>{};
    var total = 0;

    for (final item in itens) {
      final status = item['status'];
      if (status is! String) continue;

      if (filtrar) {
        final data = _dataDoItem(item);
        if (data == null) continue;
        if (inicio != null && data.isBefore(inicio)) continue;
        if (fim != null && !data.isBefore(fim)) continue;
      }

      final chave = RaStatus.fromApi(status);
      contagem[chave] = (contagem[chave] ?? 0) + 1;
      total++;
    }

    return ResumoStatus(
      contagem: contagem,
      total: total,
      filtrouPorData: filtrar || !pediuPeriodo,
    );
  }

  // ------------------------------------------------------------ internos

  DateTime? _dataDoItem(Map<String, dynamic> item) {
    for (final chave in _chavesData) {
      final valor = item[chave];
      if (valor == null) continue;
      final data = DateTime.tryParse(valor.toString());
      if (data != null) return data.toLocal();
    }
    return null;
  }

  /// `laboratorio` e `categoria` vêm nulos, como id ou como objeto.
  String _rotulo(Object? valor, Map<int, String> nomes, String prefixo) {
    if (valor == null) return '';
    if (valor is Map) {
      return (valor['nome'] ?? '$prefixo ${valor['id']}').toString();
    }
    if (valor is int) return nomes[valor] ?? '$prefixo $valor';
    return valor.toString();
  }

  Future<Object?> _get(String recurso) async {
    final http.Response resposta;
    try {
      resposta = await http
          .get(
            Uri.parse('$raApiBaseUrl/$recurso/'),
            headers: Sessao.cabecalhos(),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw RaFalhaDeRede('O servidor demorou para responder. Tente de novo.');
    } on SocketException {
      throw RaFalhaDeRede(
          'Sem conexão com a internet. Verifique a rede e tente de novo.');
    } on http.ClientException {
      throw RaFalhaDeRede(
          'Não foi possível falar com o servidor. Tente de novo.');
    }

    if (resposta.statusCode == 401 || resposta.statusCode == 403) {
      throw RaFalhaDeRede('Sua sessão expirou. Entre novamente no app.');
    }
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw RaFalhaDeRede(
          'O servidor respondeu com erro (${resposta.statusCode}).');
    }

    try {
      return jsonDecode(utf8.decode(resposta.bodyBytes));
    } on FormatException {
      throw RaFalhaDeRede('Resposta inesperada do servidor.');
    }
  }

  /// {id: nome} de um recurso; vazio se a consulta falhar.
  Future<Map<int, String>> _nomesPorId(String recurso) async {
    try {
      final nomes = <int, String>{};
      for (final item in _lista(await _get(recurso))) {
        if (item is! Map) continue;
        final id = item['id'];
        final nome = item['nome'];
        if (id is int && nome != null) nomes[id] = nome.toString();
      }
      return nomes;
    } on RaFalhaDeRede {
      return {};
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
}
