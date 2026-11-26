import 'package:flutter/material.dart';
import '../raAssetService.dart';
import '../raTheme.dart';

/// Placa com os dados do ativo, exibida sobre a câmera de RA.
/// Antes de posicionar o modelo mostra só nome e status; depois que o
/// computador está na superfície, abre com os demais dados.
class AssetInfoPlate extends StatelessWidget {
  const AssetInfoPlate({
    super.key,
    required this.ativo,
    required this.completo,
  });

  final RaAsset ativo;
  final bool completo;

  String _data(DateTime? data) {
    if (data == null) return 'Sem registro';
    final d = data.day.toString().padLeft(2, '0');
    final m = data.month.toString().padLeft(2, '0');
    return '$d/$m/${data.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: RaColors.sage, width: 1.4),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ativo.nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: raLabel(size: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Patrimônio ${ativo.patrimonio}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: RaColors.ink.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _StatusPill(status: ativo.status),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: completo
                ? _detalhes()
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _detalhes() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: [
          Divider(
            height: 1,
            thickness: 1,
            color: RaColors.sage.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _Dado('Laboratório', ativo.laboratorio)),
              const SizedBox(width: 12),
              Expanded(child: _Dado('Responsável', ativo.responsavel)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Dado('Última manutenção', _data(ativo.ultimaManutencao)),
              ),
              const SizedBox(width: 12),
              Expanded(child: _Dado('Código lido', ativo.codigo)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Dado extends StatelessWidget {
  const _Dado(this.rotulo, this.valor);

  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rotulo,
          style: TextStyle(
            fontSize: 11.5,
            color: RaColors.ink.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          valor,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: RaColors.ink,
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final RaStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: status.cor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: status.cor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            status.label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: RaColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
