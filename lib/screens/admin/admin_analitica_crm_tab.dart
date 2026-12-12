import 'package:flutter/material.dart';
import '../../main.dart';

class AdminAnaliticaCrmTab extends StatefulWidget {
  const AdminAnaliticaCrmTab({super.key});

  @override
  State<AdminAnaliticaCrmTab> createState() => _AdminAnaliticaCrmTabState();
}

class _AdminAnaliticaCrmTabState extends State<AdminAnaliticaCrmTab> {
  bool _cargando = true;
  String _periodo = '7d'; // '1d', '7d', '30d', 'all'

  int _usuariosNuevos = 0;
  int _consultasIA = 0;
  int _citasSolicitadas = 0;
  int _leadsActivos = 0;

  Map<String, int> _temasMasConsultados = {};
  List<Map<String, dynamic>> _ultimasCitas = [];
  List<Map<String, dynamic>> _clientesPotenciales = [];

  @override
  void initState() {
    super.initState();
    _cargarMetricas();
  }

  DateTime? _calcularFechaInicio() {
    final ahora = DateTime.now();
    switch (_periodo) {
      case '1d':
        return ahora.subtract(const Duration(days: 1));
      case '7d':
        return ahora.subtract(const Duration(days: 7));
      case '30d':
        return ahora.subtract(const Duration(days: 30));
      default:
        return null;
    }
  }

  Future<void> _cargarMetricas() async {
    setState(() => _cargando = true);
    try {
      final fechaDesde = _calcularFechaInicio()?.toIso8601String();

      // 1. Usuarios nuevos (clientes)
      var qUsuarios = supabase.from('perfiles').select('id').eq('rol', 'cliente');
      if (fechaDesde != null) qUsuarios = qUsuarios.gte('creado_en', fechaDesde);
      final resUsuarios = await qUsuarios;

      // 2. Consultas IA realizadas (mensajes del usuario)
      var qMensajes = supabase.from('mensajes_ia').select('id').eq('emisor', 'usuario');
      if (fechaDesde != null) qMensajes = qMensajes.gte('creado_en', fechaDesde);
      final resMensajes = await qMensajes;

      // 3. Citas solicitadas y últimas citas
      var qCitas = supabase
          .from('citas')
          .select('*, perfiles!citas_cliente_id_fkey(nombre_completo), abogados(nombre_completo)');
      if (fechaDesde != null) qCitas = qCitas.gte('creado_en', fechaDesde);
      final resCitas = await qCitas.order('creado_en', ascending: false);

      // 4. Temas / Ramas más consultadas
      var qCasos = supabase.from('casos_legales').select('ramas_derecho(nombre)');
      if (fechaDesde != null) qCasos = qCasos.gte('creado_en', fechaDesde);
      final resCasos = await qCasos;

      final Map<String, int> conteoRamas = {};
      for (final c in (resCasos as List)) {
        final nombreRama = c['ramas_derecho']?['nombre']?.toString() ?? 'Sin clasificar';
        conteoRamas[nombreRama] = (conteoRamas[nombreRama] ?? 0) + 1;
      }

      // 5. Listado de Clientes Potenciales (Leads) con trazabilidad de casos
      final resLeads = await supabase
          .from('perfiles')
          .select('*, casos_legales(id, titulo, preguntas_realizadas, estado, ramas_derecho(nombre))')
          .eq('rol', 'cliente')
          .order('creado_en', ascending: false);

      final listaLeads = List<Map<String, dynamic>>.from(resLeads);

      setState(() {
        _usuariosNuevos = (resUsuarios as List).length;
        _consultasIA = (resMensajes as List).length;
        _citasSolicitadas = (resCitas as List).length;
        _leadsActivos = listaLeads.where((l) => l['estado_lead'] != 'convertido').length;
        _temasMasConsultados = conteoRamas;
        _ultimasCitas = List<Map<String, dynamic>>.from(resCitas).take(5).toList();
        _clientesPotenciales = listaLeads;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error analítica: $e')));
      }
    }
  }

  void _abrirDetalleLead(Map<String, dynamic> lead) {
    String estadoLead = lead['estado_lead'] ?? 'nuevo';
    final notasCtrl = TextEditingController(text: lead['notas_admin'] ?? '');
    final casos = List<Map<String, dynamic>>.from(lead['casos_legales'] ?? []);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Seguimiento CRM · ${lead['nombre_completo']}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📧 ${lead['email']}   |   📱 ${lead['telefono'] ?? 'N/A'}'),
                  const SizedBox(height: 12),
                  const Text('Estado del Seguimiento:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: estadoLead,
                    items: const [
                      DropdownMenuItem(value: 'nuevo', child: Text('Nuevo')),
                      DropdownMenuItem(value: 'contactado', child: Text('Contactado')),
                      DropdownMenuItem(value: 'pendiente_pago', child: Text('Pendiente de Pago')),
                      DropdownMenuItem(value: 'convertido', child: Text('Convertido (Pagó Cita)')),
                      DropdownMenuItem(value: 'descartado', child: Text('Descartado')),
                    ],
                    onChanged: (v) => setModalState(() => estadoLead = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notasCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Notas internas del Administrador',
                      hintText: 'Ej: Se le escribió por WhatsApp, interesado en asesoría laboral...',
                    ),
                  ),
                  const Divider(height: 24),
                  const Text('Trazabilidad de Consultas del Cliente:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (casos.isEmpty)
                    const Text('Sin casos iniciados.')
                  else
                    ...casos.map((c) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.folder_open, size: 18),
                          title: Text(c['titulo'] ?? 'Consulta'),
                          subtitle: Text(
                            'Rama: ${c['ramas_derecho']?['nombre'] ?? 'Pendiente'} · ${c['preguntas_realizadas']} preguntas · Estado: ${c['estado']}',
                          ),
                        )),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                await supabase.from('perfiles').update({
                  'estado_lead': estadoLead,
                  'notas_admin': notasCtrl.text.trim(),
                  'actualizado_en': DateTime.now().toIso8601String(),
                }).eq('id', lead['id']);

                if (mounted) {
                  Navigator.pop(ctx);
                  _cargarMetricas();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Seguimiento guardado'), backgroundColor: Colors.green),
                  );
                }
              },
              child: const Text('Guardar Seguimiento'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard(String titulo, String valor, IconData icono, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: color, size: 26),
            const SizedBox(height: 8),
            Text(valor, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(titulo, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final ramasOrdenadas = _temasMasConsultados.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return RefreshIndicator(
      onRefresh: _cargarMetricas,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Filtro de período temporal
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Período:', style: TextStyle(fontWeight: FontWeight.bold)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: '1d', label: Text('1 Día')),
                  ButtonSegment(value: '7d', label: Text('7 Días')),
                  ButtonSegment(value: '30d', label: Text('1 Mes')),
                  ButtonSegment(value: 'all', label: Text('Todo')),
                ],
                selected: {_periodo},
                onSelectionChanged: (v) {
                  setState(() => _periodo = v.first);
                  _cargarMetricas();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 4 Tarjetas KPI
          GridView.count(
            crossAxisCount: MediaQuery.of(context).size.width > 700 ? 4 : 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.45,
            children: [
              _kpiCard('Usuarios Nuevos', '$_usuariosNuevos', Icons.person_add, Colors.blue),
              _kpiCard('Preguntas IA', '$_consultasIA', Icons.chat, Colors.indigo),
              _kpiCard('Citas Solicitadas', '$_citasSolicitadas', Icons.event_available, Colors.green),
              _kpiCard('Clientes Potenciales', '$_leadsActivos', Icons.trending_up, Colors.orange),
            ],
          ),
          const SizedBox(height: 16),

          // Temas más consultados
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Temas / Ramas Más Consultadas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  if (ramasOrdenadas.isEmpty)
                    const Text('Sin datos en este período.')
                  else
                    ...ramasOrdenadas.map((e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text(e.key)),
                              Chip(label: Text('${e.value} casos'), visualDensity: VisualDensity.compact),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Últimas citas solicitadas
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Últimas Citas Solicitadas', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  if (_ultimasCitas.isEmpty)
                    const Text('No hay citas en este período.')
                  else
                    ..._ultimasCitas.map((c) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.video_call, color: Color(0xFF1B365D)),
                          title: Text('${c['perfiles']?['nombre_completo']} → ${c['abogados']?['nombre_completo']}'),
                          subtitle: Text('Fecha: ${c['fecha']} · Estado: ${c['estado'].toString().toUpperCase()}'),
                        )),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // CRM de Clientes Potenciales
          const Text('CRM · Clientes Potenciales y Trazabilidad', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 8),
          ..._clientesPotenciales.map((lead) {
            final casos = (lead['casos_legales'] as List? ?? []);
            final estadoLead = lead['estado_lead'] ?? 'nuevo';
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(lead['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${lead['email']} · ${lead['telefono'] ?? 'Sin telf'}\nCasos: ${casos.length} · Nota: ${lead['notas_admin'] ?? 'Sin notas'}',
                ),
                trailing: Chip(
                  label: Text(estadoLead.toString().toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  backgroundColor: estadoLead == 'convertido' ? Colors.green.shade100 : Colors.amber.shade100,
                ),
                onTap: () => _abrirDetalleLead(lead),
              ),
            );
          }),
        ],
      ),
    );
  }
}
