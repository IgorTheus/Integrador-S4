import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../services/authService.dart';

const _sage = Color(0xFFA9D3BB);
const _ink = Color(0xFF142B20);

/// Compatibilidade com Home antiga que usava QRScannerPage.
typedef QRScannerPage = ScanScreen;

/// Fluxo: escaneia o QR -> o texto lido vira a DESCRIÇÃO -> o usuário
/// preenche o restante -> POST /ativo/.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _Opcao {
  final int id;
  final String nome;
  const _Opcao(this.id, this.nome);
}

class _ScanScreenState extends State<ScanScreen> {
  MobileScannerController _controller = _novoController();
  final _form = GlobalKey<FormState>();
  final _patrimonio = TextEditingController();
  final _nome = TextEditingController();
  final _descricao = TextEditingController();

  bool _lido = false;
  bool _enviando = false;
  bool _lanterna = false;
  String? _erro;
  String? _sucesso;

  List<_Opcao> _categorias = [];
  List<_Opcao> _laboratorios = [];
  _Opcao? _categoria;
  _Opcao? _laboratorio;

  static MobileScannerController _novoController() => MobileScannerController(
        detectionTimeoutMs: 600,
        formats: const [BarcodeFormat.qrCode],
      );

  @override
  void initState() {
    super.initState();
    _carregarOpcoes();
  }

  @override
  void dispose() {
    _controller.dispose();
    _patrimonio.dispose();
    _nome.dispose();
    _descricao.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- API
  Future<List<_Opcao>> _buscarOpcoes(String rota) async {
    try {
      final r = await http
          .get(Uri.parse('$apiBaseUrl/$rota/'), headers: Sessao.cabecalhos())
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return [];
      var dados = jsonDecode(utf8.decode(r.bodyBytes));
      if (dados is Map && dados['results'] is List) dados = dados['results'];
      if (dados is! List) return [];
      return [
        for (final e in dados)
          if (e is Map && e['id'] is int)
            _Opcao(
                e['id'] as int, '${e['nome'] ?? e['name'] ?? 'ID ${e['id']}'}')
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _carregarOpcoes() async {
    final r = await Future.wait([
      _buscarOpcoes('categoria'),
      _buscarOpcoes('laboratorio'),
    ]);
    if (!mounted) return;
    setState(() {
      _categorias = r[0];
      _laboratorios = r[1];
    });
  }

  String _mensagemDeErro(http.Response r) {
    try {
      final corpo = jsonDecode(utf8.decode(r.bodyBytes));
      if (corpo is Map) {
        final partes = <String>[];
        corpo.forEach((k, v) {
          final txt = v is List ? v.join(' ') : '$v';
          partes
              .add(k == 'detail' || k == 'non_field_errors' ? txt : '$k: $txt');
        });
        if (partes.isNotEmpty) return partes.join('\n');
      }
    } catch (_) {}
    return 'Erro ${r.statusCode} ao cadastrar o ativo.';
  }

  Future<void> _cadastrar() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final corpo = <String, dynamic>{
      'patrimonio': _patrimonio.text.trim(),
      'nome': _nome.text.trim(),
      'descricao': _descricao.text.trim(),
      if (_categoria != null) 'categoria': _categoria!.id,
      if (_laboratorio != null) 'laboratorio': _laboratorio!.id,
    };
    try {
      final r = await http
          .post(Uri.parse('$apiBaseUrl/ativo/'),
              headers: Sessao.cabecalhos(json: true), body: jsonEncode(corpo))
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (r.statusCode == 200 || r.statusCode == 201) {
        setState(() {
          _enviando = false;
          _sucesso = 'Ativo "${_nome.text.trim()}" cadastrado.';
        });
      } else {
        setState(() {
          _enviando = false;
          _erro = _mensagemDeErro(r);
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _erro = 'Sem conexão com o servidor. Tente novamente.';
      });
    }
  }

  // ------------------------------------------------------------- scanner
  void _aoDetectar(BarcodeCapture captura) {
    if (_lido) return;
    final texto = captura.barcodes
        .map((b) => b.rawValue ?? b.displayValue)
        .whereType<String>()
        .map((s) => s.trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (texto.isEmpty) return;
    _controller.stop();
    setState(() {
      _lido = true;
      _descricao.text = texto;
      _erro = null;
      _sucesso = null;
    });
  }

  void _novoScan() {
    final antigo = _controller;
    setState(() {
      _controller = _novoController();
      _lido = false;
      _lanterna = false;
      _sucesso = null;
      _erro = null;
      _patrimonio.clear();
      _nome.clear();
      _descricao.clear();
      _categoria = null;
      _laboratorio = null;
    });
    antigo.dispose();
  }

  // ----------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return PopScope(
      // No formulário, o "voltar" do sistema retorna ao leitor.
      canPop: !_lido || _enviando,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _lido && !_enviando) _novoScan();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(child: _lido ? _formulario() : _leitor()),
      ),
    );
  }

  Widget _titulo(String t, {required VoidCallback aoVoltar}) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Row(children: [
          IconButton(
            tooltip: 'Voltar',
            icon: const Icon(Icons.arrow_back, color: _ink),
            onPressed: aoVoltar,
          ),
          Expanded(
            child: Text(t,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: _ink)),
          ),
          const SizedBox(width: 48), // equilibra o botão de voltar
        ]),
      );

  Widget _leitor() {
    return Column(children: [
      _titulo('ESCANEAR ATIVO',
          aoVoltar: () => Navigator.of(context).maybePop()),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            decoration:
                BoxDecoration(border: Border.all(color: _ink, width: 2)),
            child: Stack(fit: StackFit.expand, children: [
              MobileScanner(
                controller: _controller,
                onDetect: _aoDetectar,
                errorBuilder: (context, error) => _SemCamera(erro: error),
              ),
              const Center(child: _Mira()),
              Positioned(
                right: 8,
                top: 8,
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: _sage),
                  color: _ink,
                  icon: Icon(_lanterna ? Icons.flash_on : Icons.flash_off),
                  onPressed: () async {
                    await _controller.toggleTorch();
                    setState(() => _lanterna = !_lanterna);
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
      const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Aponte para o QR Code. O texto lido será a descrição do ativo.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _ink),
        ),
      ),
    ]);
  }

  InputDecoration _dec(String rotulo) => InputDecoration(
        labelText: rotulo,
        labelStyle: const TextStyle(color: _ink),
        enabledBorder:
            const OutlineInputBorder(borderSide: BorderSide(color: _ink)),
        focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: _ink, width: 2)),
        errorBorder:
            const OutlineInputBorder(borderSide: BorderSide(color: Colors.red)),
        focusedErrorBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: Colors.red, width: 2)),
      );

  Widget _botao(String texto, VoidCallback? onTap, {bool cheio = true}) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: cheio ? _sage : Colors.white,
          foregroundColor: _ink,
          shape: const RoundedRectangleBorder(
              side: BorderSide(color: _ink, width: 1.5)),
        ),
        onPressed: onTap,
        child: Text(texto,
            style: const TextStyle(
                fontWeight: FontWeight.w700, letterSpacing: 0.5)),
      ),
    );
  }

  Widget _formulario() {
    if (_sucesso != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.check_circle_outline, size: 72, color: _ink),
          const SizedBox(height: 16),
          Text(_sucesso!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 24),
          _botao('ESCANEAR OUTRO', _novoScan),
        ]),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Form(
        key: _form,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _titulo('CADASTRAR ATIVO', aoVoltar: _enviando ? () {} : _novoScan),
          TextFormField(
            controller: _patrimonio,
            decoration: _dec('PATRIMÔNIO *'),
            textInputAction: TextInputAction.next,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Informe o patrimônio' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nome,
            decoration: _dec('NOME *'),
            textInputAction: TextInputAction.next,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Informe o nome' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _descricao,
            decoration: _dec('DESCRIÇÃO (LIDA DO QR)'),
            minLines: 2,
            maxLines: 5,
          ),
          const SizedBox(height: 12),
          _seletor('CATEGORIA', _categorias, _categoria,
              (v) => setState(() => _categoria = v)),
          const SizedBox(height: 12),
          _seletor('LABORATÓRIO', _laboratorios, _laboratorio,
              (v) => setState(() => _laboratorio = v)),
          if (_erro != null) ...[
            const SizedBox(height: 12),
            Text(_erro!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          _botao(_enviando ? 'ENVIANDO...' : 'CADASTRAR ATIVO',
              _enviando ? null : _cadastrar),
          const SizedBox(height: 10),
          _botao('ESCANEAR NOVAMENTE', _enviando ? null : _novoScan,
              cheio: false),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  Widget _seletor(String rotulo, List<_Opcao> itens, _Opcao? atual,
      ValueChanged<_Opcao?> aoMudar) {
    if (itens.isEmpty) {
      return InputDecorator(
        decoration: _dec(rotulo),
        child: const Text('Nenhuma opção disponível',
            style: TextStyle(color: Colors.black54)),
      );
    }
    return DropdownButtonFormField<_Opcao>(
      initialValue: atual,
      isExpanded: true,
      decoration: _dec(rotulo),
      items: [
        for (final o in itens) DropdownMenuItem(value: o, child: Text(o.nome))
      ],
      onChanged: aoMudar,
    );
  }
}

class _Mira extends StatelessWidget {
  const _Mira();
  @override
  Widget build(BuildContext context) => Container(
        width: 220,
        height: 220,
        decoration: BoxDecoration(border: Border.all(color: _sage, width: 3)),
      );
}

class _SemCamera extends StatelessWidget {
  final MobileScannerException erro;
  const _SemCamera({required this.erro});

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.white,
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        child: Text(
          'Não foi possível abrir a câmera.\n'
          '(${erro.errorCode.name}${erro.errorDetails?.message != null ? ': ${erro.errorDetails!.message}' : ''})',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _ink),
        ),
      );
}
