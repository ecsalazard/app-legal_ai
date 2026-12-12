import 'package:flutter/material.dart';
import '../../main.dart';

class AdminPagosTab extends StatefulWidget {
  const AdminPagosTab({super.key});

  @override
  State<AdminPagosTab> createState() => _AdminPagosTabState();
}

class _AdminPagosTabState extends State<AdminPagosTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _pagos = [];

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

      setState(() {
        _pagos = List<Map<String, dynamic>>.from(res);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar pagos: $e')));
      }
    }
  }

  Future<void> _aprobarPago(String pagoId) async {
    try {
      await supabase.from('pagos').update({
        'estado': 'aprobado',
        'validado_por': supabase.auth.currentUser?.id,
        'validado_en': DateTime.now().toIso8601String(),
      }).eq('id', pagoId);

      // Disparar correo de confirmación con enlace Google Meet vía Resend
      try {
        await supabase.functions.invoke(
          'enviar-notificacion-email',
          body: {'tipo': 'cita_confirmada', 'pago_id': pagoId},
        );
      } catch (_) {
        // Si Resend aún no está configurado, la cita igual queda confirmada en BD
      }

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


  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _cargarPagos,
      child: _pagos.isEmpty
          ? const Center(child: Text('Aún no hay reportes de pago registrados.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _pagos.length,
              itemBuilder: (context, index) {
                final p = _pagos[index];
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
                                '\$${p['monto_usd']} USD · ${p['metodo'].toString().toUpperCase()}',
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
              },
            ),
    );
  }
}
