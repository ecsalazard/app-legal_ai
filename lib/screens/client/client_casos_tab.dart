import 'package:flutter/material.dart';
import '../../main.dart';
import 'chat_legal_screen.dart';
import 'contratar_asesoria_screen.dart';
import '../../config/app_theme.dart';

class ClientCasosTab extends StatefulWidget {
  const ClientCasosTab({super.key});

  @override
  State<ClientCasosTab> createState() => _ClientCasosTabState();
}

class _ClientCasosTabState extends State<ClientCasosTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _casos = [];

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  Future<void> _cargarDatos() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final resCasos = await supabase
          .from('casos_legales')
          .select('*, ramas_derecho(nombre), pagos(estado, motivo_rechazo, creado_en)')
          .eq('cliente_id', userId)
          .order('actualizado_en', ascending: false);

      setState(() {
        _casos = List<Map<String, dynamic>>.from(resCasos);
        _cargando = false;
      });

      if (_casos.length == 1 && (_casos.first['preguntas_realizadas'] as int) == 0 && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => ChatLegalScreen(casoId: _casos.first['id'])),
          ).then((_) => _cargarDatos());
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar tus casos: $e')),
        );
      }
    }
  }

  Future<void> _crearNuevoProcesoDirecto() async {
    try {
      await supabase.from('casos_legales').insert({
        'cliente_id': supabase.auth.currentUser!.id,
        'titulo': 'Consulta Legal #${_casos.length + 1}',
      });
      await _cargarDatos();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nuevo proceso legal abierto. Escribe tus preguntas libremente; la IA clasificará la rama.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al crear proceso: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Map<String, dynamic> _infoEstado(String estado) {
    switch (estado) {
      case 'abierto_gratis':
        return {'texto': 'Consultas IA Gratis Activas', 'color': Colors.green};
      case 'limite_alcanzado':
        return {'texto': 'Preguntas Usadas · Requiere Asesoría', 'color': Colors.orange.shade800};
      case 'pendiente_pago':
        return {'texto': 'Pago en Validación', 'color': Colors.blue};
      case 'pagado':
        return {'texto': 'Pago Aprobado · Listo para Agendar', 'color': Colors.teal};
      case 'cita_agendada':
        return {'texto': 'Cita Agendada con Abogado', 'color': Colors.indigo};
      default:
        return {'texto': 'Proceso Cerrado', 'color': Colors.grey};
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final tieneProcesoAbiertoGratis = _casos.any((c) => c['estado'] == 'abierto_gratis');

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _crearNuevoProcesoDirecto,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Proceso Legal'),
      ),
      body: RefreshIndicator(
        onRefresh: _cargarDatos,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tieneProcesoAbiertoGratis ? Colors.amber.shade50 : Colors.blue.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: tieneProcesoAbiertoGratis ? Colors.amber.shade400 : Colors.blue.shade300,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    tieneProcesoAbiertoGratis ? Icons.info_outline : Icons.auto_awesome,
                    color: tieneProcesoAbiertoGratis ? Colors.amber.shade900 : AppColors.primario,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tieneProcesoAbiertoGratis
                          ? 'Tienes un proceso legal abierto con preguntas gratis pendientes. Para obtener preguntas nuevas sobre otro tema, inicia un proceso legal nuevo.'
                          : '¡Inicia un proceso legal nuevo y obtén consultas gratuitas con nuestro asistente jurídico IA!',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_casos.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    'Aún no tienes consultas legales registradas.\nPulsa "+ Nuevo Proceso Legal" para hacer tu primera consulta.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ..._casos.map((caso) {
                final realizadas = caso['preguntas_realizadas'] as int;
                final maxPreguntas = caso['max_preguntas_gratis'] as int;
                final restantes = (maxPreguntas - realizadas).clamp(0, maxPreguntas);
                final estadoInfo = _infoEstado(caso['estado']);
                final rama = caso['ramas_derecho']?['nombre'] ?? 'Clasificación pendiente';

                final pagosCaso = List<Map<String, dynamic>>.from(caso['pagos'] ?? []);
                pagosCaso.sort((a, b) => b['creado_en'].toString().compareTo(a['creado_en'].toString()));
                final ultimoPagoRechazado = pagosCaso.isNotEmpty &&
                        pagosCaso.first['estado'] == 'rechazado' &&
                        caso['estado'] == 'limite_alcanzado'
                    ? pagosCaso.first
                    : null;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                caso['titulo'],
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                            Chip(
                              label: Text(
                                estadoInfo['texto'],
                                style: TextStyle(color: estadoInfo['color'], fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              backgroundColor: (estadoInfo['color'] as Color).withValues(alpha: 0.12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Rama: $rama', style: TextStyle(color: Colors.grey.shade700)),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Preguntas gratuitas restantes: $restantes de $maxPreguntas',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text('${((realizadas / maxPreguntas) * 100).toInt()}% usado'),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: realizadas / maxPreguntas,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: restantes > 0 ? Colors.green : Colors.orange,
                        ),
                        const SizedBox(height: 12),
                        if (ultimoPagoRechazado != null) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.red.shade300),
                            ),
                            child: Text(
                              '⚠️ Hubo un problema con tu pago anterior: ${ultimoPagoRechazado['motivo_rechazo'] ?? 'Referencia no válida'}. Por favor selecciona nuevamente tu horario y reporta el pago.',
                              style: TextStyle(fontSize: 13, color: Colors.red.shade900, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                        if (caso['estado'] == 'pendiente_pago')
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '⏳ Tu pago está en revisión. En cuanto sea aprobado verás tu cita en la pestaña "Citas y Abogados".',
                              style: TextStyle(fontSize: 13, color: Color(0xFF1B365D)),
                            ),
                          )
                        else if (caso['estado'] == 'cerrado')
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '🏁 Asesoría completada y proceso cerrado. Si deseas continuar la representación con el abogado, contáctalo directamente.',
                              style: TextStyle(fontSize: 13, color: Colors.black87),
                            ),
                          )
                        else if (caso['estado'] == 'cita_agendada')
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              '✅ Cita gestionada. Revisa su estado (Confirmada, Completada o Cancelada) en la pestaña "Citas y Abogados".',
                              style: TextStyle(fontSize: 13, color: Colors.green),
                            ),
                          )
                        else
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              icon: Icon(restantes > 0 ? Icons.chat : Icons.workspace_premium),
                              label: Text(
                                restantes > 0 ? 'Continuar Chat IA' : 'Contratar Asesoría (1h)',
                              ),
                              onPressed: () {
                                if (restantes > 0) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => ChatLegalScreen(casoId: caso['id'])),
                                  ).then((_) => _cargarDatos());
                                } else {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ContratarAsesoriaScreen(
                                        casoId: caso['id'],
                                        ramaIdFiltro: caso['rama_id'],
                                      ),
                                    ),
                                  ).then((_) => _cargarDatos());
                                }
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
