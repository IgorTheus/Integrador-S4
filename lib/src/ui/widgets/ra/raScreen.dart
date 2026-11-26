import 'package:flutter/material.dart';
import '../../_core/appbar.dart';
import '../../_core/navbar.dart';
import 'raAssetService.dart';
import 'raTheme.dart';
import 'widget/raArView.dart';
import 'widget/raScannerView.dart';

enum _Etapa { intro, escaneando, carregando, ar, erro }

/// Realidade aumentada dos ativos.
///
/// Fluxo: escanear o QR Code -> consultar o ativo -> abrir a câmera de RA ->
/// posicionar o computador 3D -> ver os dados do ativo junto ao modelo.
/// O leitor de QR Code e a RA usam a câmera, então nunca ficam na tela ao
/// mesmo tempo: cada etapa substitui a anterior.
class RaScreen extends StatefulWidget {
  const RaScreen({super.key});

  @override
  State<RaScreen> createState() => _RaScreenState();
}

class _RaScreenState extends State<RaScreen> {
  final _servico = const RaAssetService();

  _Etapa _etapa = _Etapa.intro;
  String _codigo = '';
  RaAsset? _ativo;
  String _erroTitulo = '';
  String _erroMensagem = '';

  void _comecarLeitura() {
    setState(() {
      _ativo = null;
      _etapa = _Etapa.escaneando;
    });
  }

  void _voltarParaIntro() {
    setState(() {
      _ativo = null;
      _etapa = _Etapa.intro;
    });
  }

  Future<void> _aoLerCodigo(String codigo) async {
    setState(() {
      _codigo = codigo;
      _etapa = _Etapa.carregando;
    });

    try {
      final ativo = await _servico.buscarPorCodigo(codigo);
      await RaModelo.garantirNoDispositivo();
      // Dá tempo de o leitor soltar a câmera antes de a RA abrir.
      await Future<void>.delayed(const Duration(milliseconds: 350));

      if (!mounted) return;
      setState(() {
        _ativo = ativo;
        _etapa = _Etapa.ar;
      });
    } on RaAtivoNaoEncontrado {
      _mostrarErro(
        'Ativo não encontrado',
        'O código "${_resumo(codigo)}" não pertence a um patrimônio cadastrado. '
            'Confira o QR Code e escaneie de novo.',
      );
    } catch (e) {
      debugPrint('Falha ao preparar a RA: $e');
      _mostrarErro(
        'Não foi possível abrir a RA',
        'Não conseguimos preparar o modelo 3D. Reinicie o app e tente de novo.',
      );
    }
  }

  void _mostrarErro(String titulo, String mensagem) {
    if (!mounted) return;
    setState(() {
      _erroTitulo = titulo;
      _erroMensagem = mensagem;
      _etapa = _Etapa.erro;
    });
  }

  String _resumo(String texto) =>
      texto.length <= 32 ? texto : '${texto.substring(0, 32)}…';

  Widget _corpo() {
    switch (_etapa) {
      case _Etapa.intro:
        return _Intro(onComecar: _comecarLeitura);
      case _Etapa.escaneando:
        return RaScannerView(
          onDetected: _aoLerCodigo,
          onCancel: _voltarParaIntro,
        );
      case _Etapa.carregando:
        return _Carregando(codigo: _resumo(_codigo));
      case _Etapa.ar:
        return RaArView(ativo: _ativo!, onNovoScan: _comecarLeitura);
      case _Etapa.erro:
        return _Erro(
          titulo: _erroTitulo,
          mensagem: _erroMensagem,
          onTentarDeNovo: _comecarLeitura,
          onVoltar: _voltarParaIntro,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Voltar (gesto ou botão do Android) dentro da RA retorna à introdução
    // em vez de sair da tela.
    return PopScope(
      canPop: _etapa == _Etapa.intro,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _voltarParaIntro();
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

class _Intro extends StatelessWidget {
  const _Intro({required this.onComecar});

  final VoidCallback onComecar;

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
                  Container(
                    height: 170,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: RaColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: RaColors.sage, width: 1.4),
                    ),
                    child: const RaViewfinder(
                      size: 112,
                      child: Icon(
                        Icons.view_in_ar_outlined,
                        size: 54,
                        color: RaColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    'Veja o ativo em realidade aumentada',
                    style: raLabel(size: 22).copyWith(height: 1.2),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Escaneie o QR Code do patrimônio para ver o modelo 3D e '
                    'os dados dele no ambiente.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: RaColors.ink.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _Passo(1, 'Escaneie o QR Code do ativo'),
                  const _Passo(2, 'Aponte para o chão ou uma mesa'),
                  const _Passo(3, 'Toque para posicionar o computador 3D'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          RaButton(
            label: 'ESCANEAR ATIVO',
            icon: Icons.qr_code_scanner_rounded,
            onPressed: onComecar,
          ),
        ],
      ),
    );
  }
}

class _Passo extends StatelessWidget {
  const _Passo(this.numero, this.texto);

  final int numero;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: RaColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: RaColors.sage, width: 1.2),
            ),
            child: Text('$numero', style: raLabel(size: 13)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              texto,
              style: const TextStyle(fontSize: 14, color: RaColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _Carregando extends StatelessWidget {
  const _Carregando({required this.codigo});

  final String codigo;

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
            Text('Consultando o ativo…', style: raLabel(size: 16)),
            const SizedBox(height: 6),
            Text(
              codigo,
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
          RaButton(label: 'ESCANEAR DE NOVO', onPressed: onTentarDeNovo),
          const SizedBox(height: 10),
          RaButton(label: 'VOLTAR', filled: false, onPressed: onVoltar),
        ],
      ),
    );
  }
}
