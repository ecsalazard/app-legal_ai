import 'package:flutter/material.dart';
import '../../main.dart';

class AdminPagosTab extends StatefulWidget {
  const AdminPagosTab({super.key});

  @override
  State<AdminPagosTab> createState() => _AdminPagosTabState();
}

class _AdminPagosTabState extends State<AdminPagosTab> {
  bool _cargando = true;
  bool _sincronizandoBcv = false;
  List<Map<String, dynamic>> _pagos = [];
  String _tasaVigenteBcv = '0.00';
  String _fechaValorBcv = '';
  String _tasaProximaInfo = '';

  @override
  void initState() {
    super.initState();
    _cargarPagos();
  }

  Future<void> _cargarPagos() async {
    setState(() => _cargando = true);
    try {
      final res = await supabase
          .from('pagos')
          .select('*, perfiles!pagos_cliente_id_fkey(nombre_completo, email), abogados(nombre_completo), disponibilidad_abogados(fecha, hora_inicio)')
          .order('creado_en', ascending: false);

      final resCfg = await supabase.from('configuracion_app').select().inFilter('clave', [
        'tasa_bcv_usd',
        'tasa_bcv_fecha_valor',
        'tasa_bcv_proxima_usd',
      ]);

      String tasa = '0.00';
      String fechaVal = '';
      String proxima = '';
      for (final r in (resCfg as List)) {
        final k = r['clave'].toString();
        final v = r['valor'].toString();
        if (k == 'tasa_bcv_usd') tasa = v;
        if (k == 'tasa_bcv_fecha_valor') fechaVal = v;
        if (k == 'tasa_bcv_proxima_usd') proxima = v;
      }

      setState(() {
        _pagos = List<Map<String, dynamic>>.from(res);
        _tasaVigenteBcv = tasa;
        _fechaValorBcv = fechaVal;
        _tasaProximaInfo = proxima;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar pagos: $e')));
      }
    }
  }

  Future<void> _sincronizarTasaBcv() async {
    setState(() => _sincronizandoBcv = true);
    try {
      final res = await supabase.functions.invoke('actualizar-tasa-bcv');
      if (res.status == 200 && res.data != null) {
        final data = Map<String, dynamic>.from(res.data);
        final estado = data['estado']?.toString() ?? 'vigente';
        final fechaVal = data['fecha_valor']?.toString() ?? '';

        setState(() {
          if (estado == 'vigente' && data['tasa'] != null) {
            _tasaVigenteBcv = data['tasa'].toString();
            _fechaValorBcv = fechaVal;
            _tasaProximaInfo = '';
          } else if (estado == 'programada_fecha_valor') {
            _tasaProximaInfo = data['tasa_proxima']?.toString() ?? '';
            _fechaValorBcv = fechaVal;
          }
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                estado == 'programada_fecha_valor'
                    ? (data['mensaje'] ?? 'Tasa futura programada por fecha valor.')
                    : 'Tasa BCV vigente: Bs. ${data['tasa']} · Fecha valor: $fechaVal',
              ),
              backgroundColor: estado == 'programada_fecha_valor' ? Colors.blue.shade800 : Colors.green,
            ),
          );
        }
      } else {
        throw Exception(res.data?['error'] ?? 'Error al sincronizar tasa BCV');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.orange),
        );
      }
    } finally {
      if (mounted) setState(() => _sincronizandoBcv = false);
    }
  }

  Future<void> _aprobarPago(String pagoId) async {
    try {
      await supabase.from('pagos').update({
        'estado': 'aprobado',
        'validado_por': supabase.auth.currentUser?.id,
        'validado_en': DateTime.now().toIso8601String(),
      }).eq('id', pagoId);

      try {
        await supabase.functions.invoke(
          'enviar-notificacion-email',
          body: {'tipo': 'cita_confirmada', 'pago_id': pagoId},
        );
      } catch (_) {}

      _cargarPagos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pago aprobado. Se generó la cita con el historial IA y enlace Meet.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  void _rechazarPago(String pagoId) {
    final List<String> razonesFrecuentes = [
      'Número de referencia no encontrado en el banco',
      'El monto transferido no coincide con la tarifa',
      'Datos del titular o documento incorrectos',
      'Referencia duplicada o ya utilizada anteriormente',
      'Otro motivo (especificar abajo)',
    ];
    String razonSeleccionada = razonesFrecuentes.first;
    final detalleCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Rechazar Reporte de Pago'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Selecciona el motivo del rechazo:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: razonSeleccionada,
                  isExpanded: true,
                  items: razonesFrecuentes
                      .map((r) => DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setModalState(() => razonSeleccionada = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: detalleCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observación adicional (Opcional)',
                    hintText: 'Ej: Por favor verifica los últimos 6 dígitos de la referencia',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                final motivoFinal = detalleCtrl.text.trim().isEmpty
                    ? razonSeleccionada
                    : '$razonSeleccionada — ${detalleCtrl.text.trim()}';

                await supabase.from('pagos').update({
                  'estado': 'rechazado',
                  'motivo_rechazo': motivoFinal,
                  'validado_por': supabase.auth.currentUser?.id,
                  'validado_en': DateTime.now().toIso8601String(),
                }).eq('id', pagoId);

                if (mounted) {
                  Navigator.pop(ctx);
                  _cargarPagos();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pago rechazado y horario liberado.'), backgroundColor: Colors.orange),
                  );
                }
              },
              child: const Text('Confirmar Rechazo'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirBannerTasaBcv() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.teal.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.currency_exchange, color: Colors.teal.shade800),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tasa BCV vigente: Bs. $_tasaVigenteBcv / USD${_fechaValorBcv.isNotEmpty ? ' · Fecha valor: $_fechaValorBcv' : ''}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal.shade900, fontSize: 14),
                ),
              ),
            ],
          ),
          if (_tasaProximaInfo.isNotEmpty && _fechaValorBcv.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Próxima tasa publicada por BCV: Bs. $_tasaProximaInfo (entra en vigencia el $_fechaValorBcv)',
              style: TextStyle(fontSize: 12.5, color: Colors.teal.shade800),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                icon: _sincronizandoBcv
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync),
                label: Text(_sincronizandoBcv ? 'Sincronizando...' : 'Sincronizar Tasa BCV Oficial'),
                onPressed: _sincronizandoBcv ? null : _sincronizarTasaBcv,
              ),
              TextButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Ajuste Manual'),
                onPressed: () {
                  final tasaCtrl = TextEditingController(text: _tasaVigenteBcv);
                  final fechaCtrl = TextEditingController(
                    text: _fechaValorBcv.isNotEmpty
                        ? _fechaValorBcv
                        : DateTime.now().toIso8601String().split('T').first,
                  );
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Ajustar Tasa BCV Manualmente'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: tasaCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Tasa Bs. por 1 USD (Ej. 947.40)'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: fechaCtrl,
                            decoration: const InputDecoration(labelText: 'Fecha Valor (AAAA-MM-DD)'),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                        FilledButton(
                          onPressed: () async {
                            final nueva = double.tryParse(tasaCtrl.text.trim().replaceAll(',', '.'));
                            if (nueva == null || nueva <= 0) return;
                            await supabase.from('configuracion_app').upsert([
                              {'clave': 'tasa_bcv_usd', 'valor': nueva.toStringAsFixed(2)},
                              {'clave': 'tasa_bcv_fecha_valor', 'valor': fechaCtrl.text.trim()},
                              {'clave': 'tasa_bcv_proxima_usd', 'valor': ''},
                            ]);
                            if (mounted) {
                              Navigator.pop(ctx);
                              _cargarPagos();
                            }
                          },
                          child: const Text('Guardar Tasa'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _cargarPagos,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _construirBannerTasaBcv(),
          if (_pagos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aún no hay reportes de pago registrados.')),
            )
          else
            ..._pagos.map((p) {
              final estado = p['estado'] as String;
              final pendiente = estado == 'pendiente_validacion';
              final cliente = p['perfiles']?['nombre_completo'] ?? 'Cliente';
              final abogado = p['abogados']?['nombre_completo'] ?? 'Abogado';
              final fechaCita = p['disponibilidad_abogados']?['fecha'] ?? '';
              final horaCita = (p['disponibilidad_abogados']?['hora_inicio'] ?? '').toString();

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'USD ${p['monto_usd']} · ${p['metodo'].toString().toUpperCase()}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                          Chip(
                            label: Text(
                              estado.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: pendiente ? Colors.orange.shade900 : (estado == 'aprobado' ? Colors.green.shade900 : Colors.red.shade900),
                              ),
                            ),
                            backgroundColor: pendiente ? Colors.orange.shade100 : (estado == 'aprobado' ? Colors.green.shade100 : Colors.red.shade100),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Cliente: $cliente · Abogado: $abogado'),
                      if (fechaCita.isNotEmpty)
                        Text('Horario apartado: $fechaCita a las ${horaCita.length >= 5 ? horaCita.substring(0, 5) : horaCita}', style: const TextStyle(fontWeight: FontWeight.w500)),
                      const Divider(),
                      Text('Titular: ${p['titular_nombre']} (${p['documento_identidad']})'),
                      Text('Banco: ${p['banco_origen']} · Ref: #${p['numero_referencia']}'),
                      if (p['telefono_emisor'] != null) Text('Teléfono emisor: ${p['telefono_emisor']}'),
                      if (p['motivo_rechazo'] != null)
                        Text('Motivo rechazo: ${p['motivo_rechazo']}', style: const TextStyle(color: Colors.red)),
                      if (pendiente) ...[
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => _rechazarPago(p['id']),
                              icon: const Icon(Icons.close, color: Colors.red),
                              label: const Text('Rechazar', style: TextStyle(color: Colors.red)),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              onPressed: () => _aprobarPago(p['id']),
                              icon: const Icon(Icons.check),
                              label: const Text('Aprobar Pago y Crear Cita'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
