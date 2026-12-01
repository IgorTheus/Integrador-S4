import 'package:flutter/material.dart';
import 'package:integrador_s4/src/services/ativoService.dart';
import '../../_core/appbar.dart';
import '../../_core/navbar.dart';
import 'raAssetService.dart';
import 'raTheme.dart';
import 'widget/raArView.dart';

enum _Etapa { lista, carregando, ar, erro }

/// Realidade aumentada dos ativos.
///
/// Fluxo: lista de todos os ativos da API -> toque em um ativo -> a RA abre
/// com o modelo 3D da categoria dele (veja [RaTipoModelo.deCategoria]).
class RaScreen extends StatefulWidget {
  const RaScreen({super.key});

  @override
  State<RaScreen> createState() => _RaScreenState();
}

class _RaScreenState extends State<RaScreen> {
  final _servico = const AtivoService();
  final _busca = TextEditingController();

  _Etapa _etapa = _Etapa.lista;
  RaAsset? _ativo;

  // Lista
  List<RaAsset> _ativos = [];
  bool _carregandoLista = true;
  String? _erroLista;

  // Erro ao abrir a RA
  String _erroTitulo = '';
  String _erroMensagem = '';

  @override
  void initState() {
    super.initState();
    _carregarLista();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Future<void> _carregarLista() async {
    setState(() {
      _carregandoLista = true;
      _erroLista = null;
    });
    try {
      final ativos = await _servico.listar();
      if (!mounted) return;
      setState(() {
        _ativos = ativos;
        _carregandoLista = false;
      });
    } on RaFalhaDeRede catch (e) {
      if (!mounted) return;
      setState(() {
        _erroLista = e.mensagem;
        _carregandoLista = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erroLista = 'Não foi possível carregar os ativos.';
        _carregandoLista = false;
      });
    }
  }

  Future<void> _abrirAr(RaAsset ativo) async {
    setState(() {
      _ativo = ativo;
      _etapa = _Etapa.carregando;
    });
    try {
      await RaModelo.garantirNoDispositivo();
      if (!mounted) return;
      setState(() => _etapa = _Etapa.ar);
    } catch (e) {
      debugPrint('Falha ao preparar a RA: $e');
      if (!mounted) return;
      setState(() {
        _erroTitulo = 'Não foi possível abrir a RA';
        _erroMensagem =
            'Não conseguimos preparar o modelo 3D. Reinicie o app e tente de novo.';
        _etapa = _Etapa.erro;
      });
    }
  }

  void _voltarParaLista() {
    setState(() {
      _ativo = null;
      _etapa = _Etapa.lista;
    });
  }

  Iterable<RaAsset> get _filtrados {
    final termo = _busca.text.trim().toLowerCase();
    if (termo.isEmpty) return _ativos;
    return _ativos.where((a) =>
        a.nome.toLowerCase().contains(termo) ||
        a.patrimonio.toLowerCase().contains(termo) ||
        a.categoria.toLowerCase().contains(termo));
  }

  Widget _corpo() {
    switch (_etapa) {
      case _Etapa.lista:
        return _Lista(
          carregando: _carregandoLista,
          erro: _erroLista,
          ativos: _filtrados.toList(),
          busca: _busca,
          aoBuscar: () => setState(() {}),
          aoAtualizar: _carregarLista,
          aoEscolher: _abrirAr,
        );
      case _Etapa.carregando:
        return _Carregando(nome: _ativo?.nome ?? '');
      case _Etapa.ar:
        return RaArView(ativo: _ativo!, onNovoScan: _voltarParaLista);
      case _Etapa.erro:
        return _Erro(
          titulo: _erroTitulo,
          mensagem: _erroMensagem,
          onTentarDeNovo: () => _abrirAr(_ativo!),
          onVoltar: _voltarParaLista,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Voltar (gesto ou botão do Android) dentro da RA retorna à lista.
    return PopScope(
      canPop: _etapa == _Etapa.lista,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _voltarParaLista();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: const MainAppBar(userName: 'usuário'),
        body: _corpo(),
        bottomNavigationBar: const MainNavBar(currentItem: NavItem.ra),
      ),
    );
  }
}

// ---------------------------------------------------------------- lista

class _Lista extends StatelessWidget {
  const _Lista({
    required this.carregando,
    required this.erro,
    required this.ativos,
    required this.busca,
    required this.aoBuscar,
    required this.aoAtualizar,
    required this.aoEscolher,
  });

  final bool carregando;
  final String? erro;
  final List<RaAsset> ativos;
  final TextEditingController busca;
  final VoidCallback aoBuscar;
  final Future<void> Function() aoAtualizar;
  final ValueChanged<RaAsset> aoEscolher;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('REALIDADE AUMENTADA',
              textAlign: TextAlign.center, style: raLabel(size: 20)),
          const SizedBox(height: 4),
          Text(
            'Escolha um ativo para ver o modelo 3D dele.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: RaColors.ink.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: busca,
            onChanged: (_) => aoBuscar(),
            decoration: InputDecoration(
              hintText: 'Buscar por nome, patrimônio ou categoria',
              prefixIcon: const Icon(Icons.search, color: RaColors.ink),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: RaColors.sage, width: 1.4),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: RaColors.ink, width: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _conteudo()),
        ],
      ),
    );
  }

  Widget _conteudo() {
    if (carregando) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 3,
          color: RaColors.ink,
          backgroundColor: RaColors.sage,
        ),
      );
    }

    if (erro != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 36, color: Color(0xFFD9534F)),
            const SizedBox(height: 12),
            Text(erro!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: RaColors.ink)),
            const SizedBox(height: 16),
            SizedBox(
              width: 220,
              child: RaButton(label: 'TENTAR DE NOVO', onPressed: aoAtualizar),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: RaColors.ink,
      onRefresh: aoAtualizar,
      child: ativos.isEmpty
          ? ListView(children: const [
              SizedBox(height: 80),
              Center(child: Text('Nenhum ativo encontrado.')),
            ])
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: ativos.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) =>
                  _ItemAtivo(ativo: ativos[i], aoTocar: aoEscolher),
            ),
    );
  }
}

class _ItemAtivo extends StatelessWidget {
  const _ItemAtivo({required this.ativo, required this.aoTocar});

  final RaAsset ativo;
  final ValueChanged<RaAsset> aoTocar;

  @override
  Widget build(BuildContext context) {
    final modelo = RaTipoModelo.deCategoria(ativo.categoria);
    final subtitulo = [
      if (ativo.patrimonio.isNotEmpty) ativo.patrimonio,
      if (ativo.categoria.isNotEmpty) ativo.categoria,
    ].join(' · ');

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => aoTocar(ativo),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: RaColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: RaColors.sage, width: 1.4),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: RaColors.sage, width: 1.2),
              ),
              child: Icon(modelo.icone, color: RaColors.ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ativo.nome.isEmpty ? '(sem nome)' : ativo.nome,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: raLabel(size: 14.5),
                  ),
                  if (subtitulo.isNotEmpty)
                    Text(
                      subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: RaColors.ink.withValues(alpha: 0.65),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                  color: ativo.status.cor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.view_in_ar_outlined,
                size: 20, color: RaColors.ink),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------ carregando / erro

class _Carregando extends StatelessWidget {
  const _Carregando({required this.nome});

  final String nome;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: RaColors.ink,
                backgroundColor: RaColors.sage,
              ),
            ),
            const SizedBox(height: 22),
            Text('Preparando o modelo 3D…', style: raLabel(size: 16)),
            const SizedBox(height: 6),
            Text(
              nome,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: RaColors.ink.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Erro extends StatelessWidget {
  const _Erro({
    required this.titulo,
    required this.mensagem,
    required this.onTentarDeNovo,
    required this.onVoltar,
  });

  final String titulo;
  final String mensagem;
  final VoidCallback onTentarDeNovo;
  final VoidCallback onVoltar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 40,
                    color: Color(0xFFD9534F),
                  ),
                  const SizedBox(height: 16),
                  Text(titulo, style: raLabel(size: 20)),
                  const SizedBox(height: 10),
                  Text(
                    mensagem,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: RaColors.ink.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          RaButton(label: 'TENTAR DE NOVO', onPressed: onTentarDeNovo),
          const SizedBox(height: 10),
          RaButton(label: 'VOLTAR', filled: false, onPressed: onVoltar),
        ],
      ),
    );
  }
}
