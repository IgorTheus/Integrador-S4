import 'dart:ui' show Color;

/// Status do ativo. Mesmos nomes e cores usados no Dashboard.
enum RaStatus {
  disponivel('Disponível', Color(0xFF8BC48A)),
  manutencao('Manutenção', Color(0xFF4A7FD9)),
  indisponivel('Indisponível', Color(0xFFD9534F)),
  pendente('Pendente', Color(0xFFE0A030));

  const RaStatus(this.label, this.cor);

  final String label;
  final Color cor;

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

/// Dados de um ativo exibidos junto ao modelo 3D.
class RaAsset {
  const RaAsset({
    required this.codigo,
    required this.patrimonio,
    required this.nome,
    required this.laboratorio,
    required this.responsavel,
    required this.status,
    this.ultimaManutencao,
  });

  /// Texto lido do QR Code.
  final String codigo;
  final String patrimonio;
  final String nome;
  final String laboratorio;
  final String responsavel;
  final RaStatus status;
  final DateTime? ultimaManutencao;

  /// Ajuste os nomes dos campos quando a API Django existir.
  factory RaAsset.fromJson(Map<String, dynamic> json) {
    return RaAsset(
      codigo: json['codigo'] as String,
      patrimonio: json['patrimonio'] as String,
      nome: json['nome'] as String,
      laboratorio: json['laboratorio'] as String,
      responsavel: json['responsavel'] as String,
      status: RaStatus.fromApi(json['status'] as String?),
      ultimaManutencao:
          DateTime.tryParse(json['ultima_manutencao'] as String? ?? ''),
    );
  }
}

/// O QR Code não corresponde a nenhum patrimônio cadastrado.
class RaAtivoNaoEncontrado implements Exception {
  RaAtivoNaoEncontrado(this.codigo);

  final String codigo;

  @override
  String toString() => 'RaAtivoNaoEncontrado($codigo)';
}

/// Consulta os dados de um ativo pelo código do QR Code.
///
/// A API ainda não existe: por enquanto devolve dados simulados, sempre os
/// mesmos para o mesmo código (e diferentes entre códigos), para dar para
/// testar a RA com qualquer QR Code.
class RaAssetService {
  const RaAssetService();

  Future<RaAsset> buscarPorCodigo(String codigo) async {
    final limpo = codigo.trim();
    if (limpo.isEmpty) throw RaAtivoNaoEncontrado(codigo);

    // TODO(API): quando o Django REST estiver pronto, trocar o mock por:
    //   final resposta = await http.get(Uri.parse('$baseUrl/ativos/$limpo/'));
    //   if (resposta.statusCode == 404) throw RaAtivoNaoEncontrado(limpo);
    //   return RaAsset.fromJson(jsonDecode(resposta.body));
    // (exige adicionar o pacote `http` ao pubspec.yaml)
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return _simular(limpo);
  }

  RaAsset _simular(String codigo) {
    const laboratorios = [
      'Laboratório de Redes',
      'Laboratório de Informática 2',
      'Laboratório de Hardware',
      'Sala de Projetos',
    ];
    const responsaveis = [
      'Marina Duarte',
      'Carlos Henrique',
      'Fernanda Lopes',
      'Rafael Nogueira',
    ];

    final semente = codigo.codeUnits
        .fold<int>(0, (soma, c) => (soma * 31 + c) & 0x7fffffff);

    return RaAsset(
      codigo: codigo,
      patrimonio:
          codigo.length <= 16 ? codigo : 'PAT-${10000 + semente % 90000}',
      nome: 'Computador desktop',
      laboratorio: laboratorios[semente % laboratorios.length],
      responsavel: responsaveis[(semente ~/ 7) % responsaveis.length],
      status: RaStatus.values[(semente ~/ 3) % RaStatus.values.length],
      ultimaManutencao:
          DateTime.now().subtract(Duration(days: 10 + semente % 240)),
    );
  }
}
