import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../raTheme.dart';

/// Leitor de QR Code da tela de RA. Quando um código é lido, chama
/// [onDetected] uma única vez. O leitor é removido da tela antes de a RA
/// abrir, porque os dois usam a câmera e não podem rodar juntos.
class RaScannerView extends StatefulWidget {
  const RaScannerView({
    super.key,
    required this.onDetected,
    required this.onCancel,
  });

  final ValueChanged<String> onDetected;
  final VoidCallback onCancel;

  @override
  State<RaScannerView> createState() => _RaScannerViewState();
}

class _RaScannerViewState extends State<RaScannerView> {
  final MobileScannerController _controller = MobileScannerController(
    detectionTimeoutMs: 600,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool _tratado = false;
  bool _lanterna = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _aoDetectar(BarcodeCapture captura) {
    if (_tratado || captura.barcodes.isEmpty) return;

    final valor = captura.barcodes.first.rawValue;
    if (valor == null || valor.isEmpty) return;

    _tratado = true;
    widget.onDetected(valor);
  }

  void _alternarLanterna() {
    _controller.toggleTorch();
    setState(() => _lanterna = !_lanterna);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _controller,
          onDetect: _aoDetectar,
          errorBuilder: (context, error) => _SemCamera(erro: error),
        ),
        const Center(
          child: RaViewfinder(size: 230, color: Colors.white),
        ),
        Positioned(
          top: 16,
          left: 24,
          right: 24,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
            decoration: BoxDecoration(
              color: RaColors.surface.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: RaColors.sage, width: 1.2),
            ),
            child: const Text(
              'Aponte para o QR Code do ativo',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RaColors.ink,
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 20,
          child: Row(
            children: [
              _BotaoRedondo(
                icone: _lanterna ? Icons.flash_on : Icons.flash_off,
                aoTocar: _alternarLanterna,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: RaButton(
                  label: 'CANCELAR',
                  filled: false,
                  onPressed: widget.onCancel,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BotaoRedondo extends StatelessWidget {
  const _BotaoRedondo({required this.icone, required this.aoTocar});

  final IconData icone;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: aoTocar,
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(icone, color: RaColors.ink),
        ),
      ),
    );
  }
}

class _SemCamera extends StatelessWidget {
  const _SemCamera({required this.erro});

  final MobileScannerException erro;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: RaColors.ink,
      padding: const EdgeInsets.all(32),
      alignment: Alignment.center,
      child: Text(
        'Não foi possível abrir a câmera.\n\n'
        'Código: ${erro.errorCode.name}\n'
        '${erro.errorDetails?.message ?? ''}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
      ),
    );
  }
}
