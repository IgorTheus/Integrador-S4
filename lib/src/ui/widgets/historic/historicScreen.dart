import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../_core/appbar.dart';
import '../../_core/navbar.dart';
import '../../../services/ativoService.dart';
import '../ra/raAssetService.dart';

class HistoricScreen extends StatefulWidget {
  const HistoricScreen({super.key});

  @override
  State<HistoricScreen> createState() => _HistoricScreenState();
}

class _HistoricScreenState extends State<HistoricScreen> {
  static const _sage = Color(0xFFA9D3BB);

  final _searchController = TextEditingController();
  final _servico = const AtivoService();

  List<RaAsset> _ativos = [];
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _carregar({bool mostrarCarregando = true}) async {
    if (mostrarCarregando) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }

    try {
      final ativos = await _servico.listar();
      if (!mounted) return;
      setState(() {
        _ativos = ativos;
        _erro = null;
      });
    } on RaFalhaDeRede catch (e) {
      if (!mounted) return;
      if (_ativos.isEmpty) {
        setState(() => _erro = e.mensagem);
      } else {
        // Atualização falhou mas já há uma lista na tela: mantém e avisa.
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.mensagem)));
      }
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  /// Ativos que batem com o texto buscado (nome ou patrimônio).
  List<RaAsset> get _visiveis {
    final termo = _searchController.text.trim().toLowerCase();
    if (termo.isEmpty) return _ativos;
    return _ativos
        .where((a) =>
            a.nome.toLowerCase().contains(termo) ||
            a.patrimonio.toLowerCase().contains(termo))
        .toList();
  }

  /// O que vai dentro do QR Code do ativo. O app procura o ativo pelo
  /// patrimônio. Para usar o formato completo, troque por:
  ///   [a.patrimonio, a.nome, a.descricao, a.categoria, a.laboratorio]
  ///       .join(' - ')
  String _textoDoQr(RaAsset a) =>
      a.patrimonio.isNotEmpty ? a.patrimonio : (a.nome.isNotEmpty ? a.nome : '-');

  void _showAtivoDialog(RaAsset ativo) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  ativo.nome,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: _StatusPill(status: ativo.status)),
              const SizedBox(height: 18),
              Center(
                child: QrImageView(
                  data: _textoDoQr(ativo),
                  size: 200,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              _LinhaInfo('Patrimônio', ativo.patrimonio),
              if (ativo.descricao.isNotEmpty)
                _LinhaInfo('Descrição', ativo.descricao),
              if (ativo.categoria.isNotEmpty)
                _LinhaInfo('Categoria', ativo.categoria),
              _LinhaInfo(
                'Laboratório',
                ativo.laboratorio.isEmpty ? 'Sem laboratório' : ativo.laboratorio,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: _sage, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: const Text(
                    'FECHAR',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: Colors.black87),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _corpo() {
    if (_carregando) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: Colors.black87,
          backgroundColor: _sage,
        ),
      );
    }

    if (_erro != null) {
      return _Mensagem(
        texto: _erro!,
        textoBotao: 'TENTAR DE NOVO',
        aoTocar: _carregar,
      );
    }

    final lista = _visiveis;

    if (lista.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _carregar(mostrarCarregando: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 80),
            Center(
              child: Text(
                _ativos.isEmpty
                    ? 'Nenhum ativo cadastrado'
                    : 'Nenhum ativo com esse nome',
                style: const TextStyle(color: Colors.black45),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _carregar(mostrarCarregando: false),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: lista.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final ativo = lista[index];

          return GestureDetector(
            onTap: () => _showAtivoDialog(ativo),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _sage),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QrImageView(
                    data: _textoDoQr(ativo),
                    size: 56,
                    backgroundColor: Colors.white,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ativo.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _StatusPill(status: ativo.status),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Patrimônio ${ativo.patrimonio}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.black54),
                        ),
                        if (ativo.descricao.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            ativo.descricao,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12, color: Colors.black54),
                          ),
                        ],
                        if (ativo.laboratorio.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.science_outlined,
                                  size: 14, color: Colors.black45),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  ativo.laboratorio,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.black54),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Icon(Icons.chevron_right, color: Colors.black38),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const MainAppBar(userName: 'usuário'),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar por nome...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: const Color(0xFFF7F8F7),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(child: _corpo()),
          ],
        ),
      ),
      bottomNavigationBar: const MainNavBar(currentItem: NavItem.historico),
    );
  }
}

class _LinhaInfo extends StatelessWidget {
  const _LinhaInfo(this.rotulo, this.valor);

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo,
              style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          const SizedBox(height: 1),
          Text(valor,
              style:
                  const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final RaStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: status.cor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: status.cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _Mensagem extends StatelessWidget {
  const _Mensagem({
    required this.texto,
    required this.textoBotao,
    required this.aoTocar,
  });

  final String texto;
  final String textoBotao;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 40, color: Colors.black38),
            const SizedBox(height: 12),
            Text(
              texto,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, height: 1.4),
            ),
            const SizedBox(height: 18),
            OutlinedButton(
              onPressed: aoTocar,
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                side: const BorderSide(color: Color(0xFFA9D3BB), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              child: Text(
                textoBotao,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, color: Colors.black87),
              ),
            ),
          ],
        ),
      ),
    );
  }
}