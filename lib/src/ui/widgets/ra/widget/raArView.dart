import 'dart:io';
import 'dart:math' as math;

import 'package:ar_flutter_plugin_plus/datatypes/config_planedetection.dart';
import 'package:ar_flutter_plugin_plus/datatypes/hittest_result_types.dart';
import 'package:ar_flutter_plugin_plus/datatypes/node_types.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_anchor_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_location_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_object_manager.dart';
import 'package:ar_flutter_plugin_plus/managers/ar_session_manager.dart';
import 'package:ar_flutter_plugin_plus/models/ar_anchor.dart';
import 'package:ar_flutter_plugin_plus/models/ar_hittest_result.dart';
import 'package:ar_flutter_plugin_plus/models/ar_node.dart';
import 'package:ar_flutter_plugin_plus/widgets/ar_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:vector_math/vector_math_64.dart' as vm;

import '../raAssetService.dart';
import '../raTheme.dart';
import 'assetInfoPlate.dart';

/// O modelo 3D usado por todos os ativos.
class RaModelo {
  RaModelo._();

  /// Caminho do .glb dentro dos assets do Flutter.
  static const asset = 'assets/models/computador.glb';

  /// Nome do arquivo na pasta de documentos do app.
  static const arquivo = 'computador.glb';

  /// Tamanho ao posicionar numa superfície (1.0 = tamanho real, ~0,9 m).
  static const escala = 0.8;

  /// Tamanho inicial no botão "Ver ativo em 3D".
  static const escalaVisualizacao = 1.0;

  /// Limites do zoom por pinça.
  static const escalaMinima = 0.2;
  static const escalaMaxima = 4.0;

  /// Distância à frente da câmera ao abrir o 3D, em metros.
  static const distanciaVisualizacao = 1.5;

  /// Quanto abaixo da altura da câmera o modelo aparece.
  static const alturaAbaixoDaCamera = 0.5;

  static String? _caminhoCompleto;

  /// Caminho absoluto do modelo no aparelho. O plugin abre o arquivo
  /// exatamente por esse caminho, então o nome solto não basta.
  static String get caminho => _caminhoCompleto ?? arquivo;

  static Future<void> garantirNoDispositivo() async {
    final pasta = await getApplicationDocumentsDirectory();
    final destino = File('${pasta.path}/$arquivo');
    final bytes = (await rootBundle.load(asset)).buffer.asUint8List();

    if (!await destino.exists() || await destino.length() != bytes.length) {
      await destino.writeAsBytes(bytes, flush: true);
    }
    _caminhoCompleto = destino.path;
  }
}

/// Câmera de RA: detecta superfícies e posiciona o computador 3D onde o
/// usuário tocar, ou o mostra solto à frente da câmera (botão "Ver ativo em
/// 3D"), onde dá para girar, aproximar e mover com os dedos. O HUD (dica,
/// placa de dados e botões) pode ser escondido para ver melhor o ativo.
class RaArView extends StatefulWidget {
  const RaArView({
    super.key,
    required this.ativo,
    required this.onNovoScan,
  });

  final RaAsset ativo;
  final VoidCallback onNovoScan;

  @override
  State<RaArView> createState() => _RaArViewState();
}

class _RaArViewState extends State<RaArView> {
  /// Radianos de giro por pixel arrastado.
  static const _sensibilidadeGiro = 0.01;

  /// Metros de deslocamento por pixel, com dois dedos.
  static const _sensibilidadeMover = 0.002;

  ARSessionManager? _sessao;
  ARObjectManager? _objetos;
  ARAnchorManager? _ancoras;

  ARPlaneAnchor? _ancora; // modelo posicionado por toque
  ARNode? _noVisualizacao; // modelo solto do botão "Ver ativo em 3D"
  bool _posicionado = false;
  bool _abrindo3d = false;
  bool _hudVisivel = true;
  String? _aviso;

  // Estado do modelo solto (modo 3D).
  vm.Vector3 _posicao = vm.Vector3.zero();
  vm.Vector3 _direita = vm.Vector3(1, 0, 0); // "direita" da câmera, horizontal
  double _base = 0; // direção para onde o usuário olhava ao abrir
  double _pitch = 0; // inclinação (cima/baixo)
  double _yaw = 0; // giro em volta do eixo vertical
  double _escalaAtual = RaModelo.escalaVisualizacao;
  double _escalaBase = RaModelo.escalaVisualizacao;
  int _ultimosDedos = 0;

  @override
  void dispose() {
    _sessao?.dispose();
    super.dispose();
  }

  Future<void> _aoCriarAr(
    ARSessionManager sessao,
    ARObjectManager objetos,
    ARAnchorManager ancoras,
    ARLocationManager localizacao,
  ) async {
    _sessao = sessao;
    _objetos = objetos;
    _ancoras = ancoras;

    await sessao.onInitialize(
      showFeaturePoints: false,
      showPlanes: true,
      showWorldOrigin: false,
      handleTaps: true,
    );
    objetos.onInitialize();
    sessao.onPlaneOrPointTap = _aoTocarNoPlano;
  }

  /// Remove o computador que estiver na cena (por toque ou por botão).
  Future<void> _limparModelo() async {
    final ancora = _ancora;
    final no = _noVisualizacao;
    _ancora = null;
    _noVisualizacao = null;

    if (ancora != null) await _ancoras?.removeAnchor(ancora);
    if (no != null) await _objetos?.removeNode(no);
  }

  Future<void> _aoTocarNoPlano(List<ARHitTestResult> toques) async {
    final planos = toques.where((t) => t.type == ARHitTestResultType.plane);
    final ancoras = _ancoras;
    final objetos = _objetos;
    if (planos.isEmpty || ancoras == null || objetos == null) return;

    // Um único computador por vez: tocar em outro ponto move o modelo.
    await _limparModelo();

    final novaAncora =
        ARPlaneAnchor(transformation: planos.first.worldTransform);
    final ancoraOk = await ancoras.addAnchor(novaAncora);
    if (ancoraOk != true) {
      _mostrarAviso(
          'Não foi possível fixar esse ponto. Toque em outro lugar da superfície.');
      return;
    }

    final no = ARNode(
      type: NodeType.fileSystemAppFolderGLB,
      uri: RaModelo.caminho,
      scale: vm.Vector3(RaModelo.escala, RaModelo.escala, RaModelo.escala),
      position: vm.Vector3(0.0, 0.0, 0.0),
      rotation: vm.Vector4(1.0, 0.0, 0.0, 0.0),
    );
    final noOk = await objetos.addNode(no, planeAnchor: novaAncora);
    if (noOk != true) {
      await ancoras.removeAnchor(novaAncora);
      _mostrarAviso(
          'Não foi possível carregar o modelo 3D. Escaneie o ativo de novo.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _ancora = novaAncora;
      _posicionado = true;
      _aviso = null;
    });
  }

  // ---------------------------------------------------------------- modo 3D

  /// Botão "Ver ativo em 3D": mostra o modelo; tocando de novo, oculta.
  Future<void> _alternar3d() async {
    if (_abrindo3d) return;

    if (_noVisualizacao != null) {
      await _limparModelo();
      if (!mounted) return;
      setState(() {
        _posicionado = false;
        _aviso = null;
      });
      return;
    }

    final sessao = _sessao;
    final objetos = _objetos;
    if (sessao == null || objetos == null) return;

    setState(() => _abrindo3d = true);
    try {
      final pose = await sessao.getCameraPose();
      if (pose == null) {
        _mostrarAviso(
            'A câmera ainda está se localizando. Mova o celular devagar e tente de novo.');
        return;
      }

      final frente = _frenteHorizontal(pose);
      final camera = pose.getTranslation();

      _posicao = vm.Vector3(
        camera.x + frente.x * RaModelo.distanciaVisualizacao,
        camera.y - RaModelo.alturaAbaixoDaCamera,
        camera.z + frente.z * RaModelo.distanciaVisualizacao,
      );
      _direita = _direitaHorizontal(pose);
      // A frente do modelo (+Z) aponta de volta para o usuário.
      _base = math.atan2(-frente.x, -frente.z);
      _pitch = 0;
      _yaw = 0;
      _escalaAtual = RaModelo.escalaVisualizacao;
      _escalaBase = _escalaAtual;

      await _limparModelo();

      final no = ARNode(
        type: NodeType.fileSystemAppFolderGLB,
        uri: RaModelo.caminho,
        transformation: _matriz(),
      );
      final ok = await objetos.addNode(no);
      if (ok != true) {
        _mostrarAviso(
            'Não foi possível carregar o modelo 3D. Escaneie o ativo de novo.');
        return;
      }

      _noVisualizacao = no;
      if (!mounted) return;
      setState(() {
        _posicionado = true;
        _aviso = null;
      });
    } finally {
      if (mounted) setState(() => _abrindo3d = false);
    }
  }

  vm.Vector3 _frenteHorizontal(vm.Matrix4 pose) {
    final v = pose.getRotation().transformed(vm.Vector3(0, 0, -1));
    v.y = 0;
    if (v.length < 0.01) {
      v.setValues(0, 0, -1); // olhando reto para cima/baixo
    }
    return v..normalize();
  }

  vm.Vector3 _direitaHorizontal(vm.Matrix4 pose) {
    final v = pose.getRotation().transformed(vm.Vector3(1, 0, 0));
    v.y = 0;
    if (v.length < 0.01) {
      v.setValues(1, 0, 0);
    }
    return v..normalize();
  }

  vm.Matrix4 _matriz() {
    return vm.Matrix4.identity()
      ..setTranslation(_posicao)
      ..rotateY(_base)
      ..rotateX(_pitch)
      ..rotateY(_yaw)
      ..scaleByVector3(vm.Vector3.all(_escalaAtual));
  }

  void _aplicarTransformacao() {
    final no = _noVisualizacao;
    if (no == null) return;
    no.transform = _matriz();
  }

  void _aoIniciarGesto(ScaleStartDetails d) {
    _escalaBase = _escalaAtual;
    _ultimosDedos = d.pointerCount;
    // Atualiza para onde é "direita" caso o usuário tenha andado/girado.
    _sessao?.getCameraPose().then((pose) {
      if (pose != null) _direita = _direitaHorizontal(pose);
    });
  }

  void _aoMoverGesto(ScaleUpdateDetails d) {
    if (_noVisualizacao == null) return;

    // O Flutter reinicia a escala ao entrar/sair um dedo: reancora.
    if (d.pointerCount != _ultimosDedos) {
      _ultimosDedos = d.pointerCount;
      _escalaBase = _escalaAtual;
    }

    if (d.pointerCount >= 2) {
      // Pinça: zoom. Arrastar com dois dedos: mover.
      _escalaAtual = (_escalaBase * d.scale)
          .clamp(RaModelo.escalaMinima, RaModelo.escalaMaxima);
      _posicao
        ..x += _direita.x * d.focalPointDelta.dx * _sensibilidadeMover
        ..z += _direita.z * d.focalPointDelta.dx * _sensibilidadeMover
        ..y -= d.focalPointDelta.dy * _sensibilidadeMover;
    } else {
      // Um dedo: girar.
      _yaw += d.focalPointDelta.dx * _sensibilidadeGiro;
      _pitch =
          (_pitch + d.focalPointDelta.dy * _sensibilidadeGiro).clamp(-1.2, 1.2);
    }
    _aplicarTransformacao();
  }

  void _mostrarAviso(String texto) {
    if (!mounted) return;
    setState(() => _aviso = texto);
  }

  void _alternarHud() => setState(() => _hudVisivel = !_hudVisivel);

  @override
  Widget build(BuildContext context) {
    final modo3d = _noVisualizacao != null;

    final String instrucao;
    if (_aviso != null) {
      instrucao = _aviso!;
    } else if (modo3d) {
      instrucao = 'Arraste para girar, pinça para zoom, dois dedos para mover';
    } else if (_posicionado) {
      instrucao = 'Toque em outro ponto para mover o computador';
    } else {
      instrucao =
          'Toque numa superfície para posicionar o computador ou use VER ATIVO EM 3D';
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ARView(
          onARViewCreated: _aoCriarAr,
          planeDetectionConfig: PlaneDetectionConfig.horizontalAndVertical,
        ),
        // Só no modo 3D: captura os gestos de girar/zoom/mover. Fora dele,
        // os toques passam para a câmera de RA (posicionar em superfície).
        if (modo3d)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: _aoIniciarGesto,
              onScaleUpdate: _aoMoverGesto,
            ),
          ),
        if (_hudVisivel)
          Positioned(
            top: 14,
            left: 16,
            right: 76, // deixa espaço para o botão de ocultar o HUD
            child: IgnorePointer(
              child: _Instrucao(texto: instrucao, alerta: _aviso != null),
            ),
          ),
        if (_hudVisivel)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AssetInfoPlate(ativo: widget.ativo, completo: _posicionado),
                const SizedBox(height: 10),
                RaButton(
                  label: _abrindo3d
                      ? 'ABRINDO…'
                      : (modo3d ? 'OCULTAR ATIVO 3D' : 'VER ATIVO EM 3D'),
                  icon: modo3d
                      ? Icons.visibility_off_outlined
                      : Icons.view_in_ar_outlined,
                  onPressed: _alternar3d,
                ),
                const SizedBox(height: 8),
                RaButton(
                  label: 'ESCANEAR OUTRO ATIVO',
                  filled: false,
                  icon: Icons.qr_code_scanner_rounded,
                  onPressed: widget.onNovoScan,
                ),
              ],
            ),
          ),
        // Sempre visível: mostra/esconde o HUD.
        Positioned(
          top: 14,
          right: 16,
          child: _BotaoHud(
            hudVisivel: _hudVisivel,
            aoTocar: _alternarHud,
          ),
        ),
      ],
    );
  }
}

class _BotaoHud extends StatelessWidget {
  const _BotaoHud({required this.hudVisivel, required this.aoTocar});

  final bool hudVisivel;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RaColors.surface.withValues(alpha: 0.96),
      shape: CircleBorder(
        side: BorderSide(color: RaColors.sage, width: 1.4),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: aoTocar,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            hudVisivel ? Icons.fullscreen : Icons.fullscreen_exit,
            color: RaColors.ink,
            semanticLabel:
                hudVisivel ? 'Ocultar interface' : 'Mostrar interface',
          ),
        ),
      ),
    );
  }
}

class _Instrucao extends StatelessWidget {
  const _Instrucao({required this.texto, required this.alerta});

  final String texto;
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        color: RaColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: alerta ? const Color(0xFFE0A030) : RaColors.sage,
          width: 1.4,
        ),
      ),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: RaColors.ink,
          height: 1.3,
        ),
      ),
    );
  }
}
