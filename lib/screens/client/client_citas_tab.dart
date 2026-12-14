import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../shared/documentos_cliente_widget.dart';

class ClientCitasTab extends StatefulWidget {
  const ClientCitasTab({super.key});

  @override
  State<ClientCitasTab> createState() => _ClientCitasTabState();
}

class _ClientCitasTabState extends State<ClientCitasTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _citas = [];

  @override
  void initState() {
    super.initState();
    _cargarCitas();
  }

  Future<void> _cargarCitas() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final resCitas = await supabase
          .from('citas')
          .select('*, abogados(id, nombre_completo, ramas_derecho!abogados_rama_id_fkey(nombre))')
          .eq('cliente_id', userId)
          .order('fecha', ascending: false);

      setState(() {
        _citas = List<Map<String, dynamic>>.from(resCitas);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _abrirReprogramacionGratis(Map<String, dynamic> cita) async {
    final abogadoId = cita['abogado_id'];
    final abogadoNombre = cita['abogados']?['nombre_completo'] ?? 'el abogado';
    final hoy = DateTime.now().toIso8601String().split('T').first;

    final resHorarios = await supabase
        .from('disponibilidad_abogados')
        .select()
        .eq('abogado_id', abogadoId)
        .eq('reservado', false)
        .gte('fecha', hoy)
        .order('fecha', ascending: true)
        .order('hora_inicio', ascending: true);

    final horariosLibres = List<Map<String, dynamic>>.from(resHorarios);
    if (!mounted) return;

    final Map<String, List<Map<String, dynamic>>> porFecha = {};
    for (final h in horariosLibres) {
      porFecha.putIfAbsent(h['fecha'].toString(), () => []).add(h);
    }

    DateTime mesCalendario = DateTime(DateTime.now().year, DateTime.now().month, 1);
    String? fechaElegidaStr;
    Map<String, dynamic>? bloqueElegido;

    if (horariosLibres.isNotEmpty) {
      fechaElegidaStr = horariosLibres.first['fecha'].toString();
      final primeraFecha = DateTime.parse(fechaElegidaStr);
      mesCalendario = DateTime(primeraFecha.year, primeraFecha.month, 1);
    }

    const nombresMeses = [
      '', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final diasEnMes = DateUtils.getDaysInMonth(mesCalendario.year, mesCalendario.month);
          final primerDiaSemana = DateTime(mesCalendario.year, mesCalendario.month, 1).weekday;
          final horasDelDia = fechaElegidaStr != null ? (porFecha[fechaElegidaStr!] ?? []) : [];

          return AlertDialog(
            title: Text('Reprogramar Cita con $abogadoNombre'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: horariosLibres.isEmpty
                    ? const Text(
                        'El abogado aún no tiene nuevos bloques horarios cargados en su calendario. Por favor intenta más tarde o contacta a soporte.',
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tu pago ya está aprobado. Selecciona un día activo en verde y luego elige la hora:',
                            style: TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.chevron_left),
                                onPressed: () => setModalState(() {
                                  mesCalendario = DateTime(mesCalendario.year, mesCalendario.month - 1, 1);
                                }),
                              ),
                              Text(
                                '${nombresMeses[mesCalendario.month]} ${mesCalendario.year}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              IconButton(
                                icon: const Icon(Icons.chevron_right),
                                onPressed: () => setModalState(() {
                                  mesCalendario = DateTime(mesCalendario.year, mesCalendario.month + 1, 1);
                                }),
                              ),
                            ],
                          ),
                          const Row(
                            children: [
                              Expanded(child: Center(child: Text('Lun', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Mar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Mié', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Jue', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Vie', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Sáb', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                              Expanded(child: Center(child: Text('Dom', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              childAspectRatio: 1.45,
                              mainAxisSpacing: 4,
                              crossAxisSpacing: 4,
                            ),
                            itemCount: (primerDiaSemana - 1) + diasEnMes,
                            itemBuilder: (context, index) {
                              if (index < primerDiaSemana - 1) return const SizedBox.shrink();
                              final diaNum = index - (primerDiaSemana - 1) + 1;
                              final fechaCelda = DateTime(mesCalendario.year, mesCalendario.month, diaNum);
                              final fechaStr = fechaCelda.toIso8601String().split('T').first;
                              final tieneCupos = porFecha.containsKey(fechaStr);
                              final esSeleccionado = fechaStr == fechaElegidaStr;

                              return InkWell(
                                onTap: tieneCupos
                                    ? () => setModalState(() {
                                          fechaElegidaStr = fechaStr;
                                          bloqueElegido = null;
                                        })
                                    : null,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: esSeleccionado
                                        ? const Color(0xFF1B365D)
                                        : (tieneCupos ? Colors.green.shade50 : Colors.grey.shade100),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: tieneCupos ? Colors.green : Colors.grey.shade200,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '$diaNum',
                                      style: TextStyle(
                                        fontWeight: tieneCupos ? FontWeight.bold : FontWeight.normal,
                                        color: esSeleccionado
                                            ? Colors.white
                                            : (tieneCupos ? Colors.green.shade900 : Colors.grey.shade400),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          if (fechaElegidaStr != null && horasDelDia.isNotEmpty) ...[
                            const Divider(height: 20),
                            Text(
                              'Horas disponibles para el $fechaElegidaStr:',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: horasDelDia.map((h) {
                                final sel = bloqueElegido?['id'] == h['id'];
                                final ini = h['hora_inicio'].toString().substring(0, 5);
                                final fin = h['hora_fin'].toString().substring(0, 5);
                                return ChoiceChip(
                                  avatar: Icon(Icons.access_time, size: 16, color: sel ? Colors.white : Colors.green),
                                  label: Text('$ini - $fin'),
                                  selected: sel,
                                  onSelected: (_) => setModalState(() => bloqueElegido = h),
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              if (horariosLibres.isNotEmpty)
                FilledButton.icon(
                  icon: const Icon(Icons.event_available),
                  label: const Text('Confirmar Nuevo Horario'),
                  onPressed: bloqueElegido == null
                      ? null
                      : () async {
                          try {
                            await supabase
                                .from('disponibilidad_abogados')
                                .update({'reservado': true})
                                .eq('id', bloqueElegido!['id']);

                            await supabase.from('citas').update({
                              'disponibilidad_id': bloqueElegido!['id'],
                              'fecha': bloqueElegido!['fecha'],
                              'hora_inicio': bloqueElegido!['hora_inicio'],
                              'hora_fin': bloqueElegido!['hora_fin'],
                              'estado': 'programada',
                              'motivo_cancelacion': null,
                              'reprogramada_por': 'cliente',
                            }).eq('id', cita['id']);

                            if (mounted) {
                              Navigator.pop(ctx);
                              _cargarCitas();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('¡Cita reprogramada con éxito!'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Error al reprogramar: $e'), backgroundColor: Colors.red),
                              );
                            }
                          }
                        },
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.event_available, size: 18),
                text: 'Mis Citas (${_citas.length})',
              ),
              const Tab(
                icon: Icon(Icons.picture_as_pdf, size: 18),
                text: 'Documentos PDF',
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                // PESTAÑA 1: LISTADO DE CITAS
                RefreshIndicator(
                  onRefresh: _cargarCitas,
                  child: _citas.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(24),
                          children: const [
                            SizedBox(height: 80),
                            Center(
                              child: Text(
                                'Aún no tienes citas registradas.\nVe a la pestaña "Abogados" o finaliza tus consultas IA para agendar tu primera sesión.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _citas.length,
                          itemBuilder: (context, index) {
                            final cita = _citas[index];
                            final abogadoNombre = cita['abogados']?['nombre_completo'] ?? 'Abogado Asignado';
                            final estado = cita['estado'] as String;
                            final esProgramada = estado == 'programada';
                            final esCompletada = estado == 'completada';
                            final esCancelada = estado == 'cancelada';
                            final meetUrl = cita['enlace_meet'] as String?;
                            final inicio = cita['hora_inicio'].toString().substring(0, 5);
                            final fin = cita['hora_fin'].toString().substring(0, 5);

                            Color cardColor = Colors.indigo.shade50;
                            if (esCompletada) cardColor = Colors.grey.shade100;
                            if (esCancelada) cardColor = Colors.orange.shade50;

                            return Card(
                              color: cardColor,
                              margin: const EdgeInsets.only(bottom: 12),
                              child: Padding(
                                padding: const EdgeInsets.all(14.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: esCancelada
                                              ? Colors.orange.shade800
                                              : (esCompletada ? Colors.green.shade700 : const Color(0xFF1B365D)),
                                          foregroundColor: Colors.white,
                                          child: Icon(
                                            esCancelada
                                                ? Icons.event_busy
                                                : (esCompletada ? Icons.check_circle : Icons.video_call),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(abogadoNombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              Text('Fecha: ${cita['fecha']} · $inicio - $fin'),
                                            ],
                                          ),
                                        ),
                                        Chip(
                                          label: Text(
                                            esProgramada
                                                ? 'CONFIRMADA'
                                                : (esCompletada ? 'COMPLETADA' : 'CANCELADA'),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: esCancelada
                                                  ? Colors.orange.shade900
                                                  : (esCompletada ? Colors.green.shade900 : Colors.indigo.shade900),
                                            ),
                                          ),
                                          backgroundColor: esCancelada
                                              ? Colors.orange.shade200
                                              : (esCompletada ? Colors.green.shade100 : Colors.indigo.shade100),
                                        ),
                                      ],
                                    ),
                                    if (esProgramada && meetUrl != null && meetUrl.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: FilledButton.icon(
                                          icon: const Icon(Icons.copy, size: 16),
                                          label: const Text('Copiar Link Google Meet'),
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: meetUrl));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('Enlace de Google Meet copiado al portapapeles')),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                    if (esCancelada) ...[
                                      const SizedBox(height: 10),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: Colors.orange.shade300),
                                        ),
                                        child: Text(
                                          '⚠️ El abogado canceló esta sesión: ${cita['motivo_cancelacion'] ?? 'Motivo no especificado'}. Por favor elige un nuevo horario sin costo adicional.',
                                          style: TextStyle(fontSize: 13, color: Colors.orange.shade900),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: FilledButton.icon(
                                          style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800),
                                          icon: const Icon(Icons.calendar_month),
                                          label: const Text('Reprogramar Cita Ahora'),
                                          onPressed: () => _abrirReprogramacionGratis(cita),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // PESTAÑA 2: REPOSITORIO DE DOCUMENTOS PDF DEL CLIENTE
                SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: DocumentosClienteWidget(
                    clienteId: supabase.auth.currentUser!.id,
                    rolActual: 'cliente',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
