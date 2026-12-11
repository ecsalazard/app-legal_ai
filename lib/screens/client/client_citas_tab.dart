import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class ClientCitasTab extends StatefulWidget {
  const ClientCitasTab({super.key});

  @override
  State<ClientCitasTab> createState() => _ClientCitasTabState();
}

class _ClientCitasTabState extends State<ClientCitasTab> {
  bool _cargando = true;
  bool _esClienteExistente = false; // True si ya ha realizado consultas o casos previos
  List<Map<String, dynamic>> _citas = [];
  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _ramas = [];
  String _ramaFiltroId = 'todas';

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;

      final resCitas = await supabase
          .from('citas')
          .select('*, abogados(nombre_completo, ramas_derecho!abogados_rama_id_fkey(nombre))')
          .eq('cliente_id', userId)
          .order('fecha', ascending: true);

      final resAbogados = await supabase
          .from('abogados')
          .select('*, abogado_ramas(rama_id, ramas_derecho(id, nombre)), categorias_asesoria(id, nombre_mostrar)')
          .eq('activo', true)
          .order('valoracion', ascending: false);

      final resRamas = await supabase
          .from('ramas_derecho')
          .select()
          .eq('activa', true)
          .order('nombre');

      // Verificar si el cliente ya tiene historial previo (más de 1 caso o algún caso con preguntas usadas)
      final resCasos = await supabase
          .from('casos_legales')
          .select('id, preguntas_realizadas')
          .eq('cliente_id', userId);
      final listaCasos = List<Map<String, dynamic>>.from(resCasos);
      final yaUsoApp = listaCasos.length > 1 || listaCasos.any((c) => (c['preguntas_realizadas'] as int) > 0);

      setState(() {
        _citas = List<Map<String, dynamic>>.from(resCitas);
        _abogados = List<Map<String, dynamic>>.from(resAbogados);
        _ramas = List<Map<String, dynamic>>.from(resRamas);
        _esClienteExistente = yaUsoApp;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _iniciarContratacionDirecta(Map<String, dynamic> abogado) async {
    try {
      final userId = supabase.auth.currentUser!.id;
      // Crear un caso directo en estado pendiente_pago vinculado a la categoría del abogado elegido
      await supabase.from('casos_legales').insert({
        'cliente_id': userId,
        'titulo': 'Asesoría Directa con ${abogado['nombre_completo']}',
        'categoria_seleccionada_id': abogado['categoria_id'],
        'estado': 'pendiente_pago',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Solicitud iniciada con ${abogado['nombre_completo']} (\$${abogado['tarifa_personalizada']} USD). En la Fase 4 se abrirá aquí el reporte de Pago Móvil/Zelle.',
            ),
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

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final abogadosFiltrados = _ramaFiltroId == 'todas'
        ? _abogados
        : _abogados.where((a) {
            final ramasAbg = (a['abogado_ramas'] as List? ?? []);
            return ramasAbg.any((r) => r['rama_id'] == _ramaFiltroId);
          }).toList();

    return RefreshIndicator(
      onRefresh: _cargarTodo,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Mis Citas Programadas',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (_citas.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  'Aún no tienes citas programadas.',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
            )
          else
            ..._citas.map((cita) {
              final abogadoNombre = cita['abogados']?['nombre_completo'] ?? 'Abogado Asignado';
              final meetUrl = cita['enlace_meet'] as String?;

              return Card(
                color: Colors.indigo.shade50,
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF1B365D),
                    foregroundColor: Colors.white,
                    child: Icon(Icons.video_call),
                  ),
                  title: Text(abogadoNombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    'Fecha: ${cita['fecha']} | Hora: ${cita['hora_inicio'].toString().substring(0, 5)} - ${cita['hora_fin'].toString().substring(0, 5)}\nEstado: ${cita['estado'].toString().toUpperCase()}',
                  ),
                  trailing: meetUrl != null && meetUrl.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.copy, color: Color(0xFF1B365D)),
                          tooltip: 'Copiar enlace Google Meet',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: meetUrl));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Enlace de Google Meet copiado al portapapeles')),
                            );
                          },
                        )
                      : null,
                ),
              );
            }),

          const Divider(height: 32),

          const Text(
            'Abogados Especialistas Disponibles',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          SelectorTeclado<String>(
            label: 'Filtrar por Especialización',
            icon: Icons.filter_list,
            value: _ramaFiltroId,
            items: [
              const DropdownMenuItem(value: 'todas', child: Text('Todas las especializaciones')),
              ..._ramas.map((r) => DropdownMenuItem<String>(value: r['id'], child: Text(r['nombre']))),
            ],
            onChanged: (val) => setState(() => _ramaFiltroId = val ?? 'todas'),
          ),
          const SizedBox(height: 14),

          if (abogadosFiltrados.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: Center(child: Text('No hay abogados activos en esta especialización actualmente.')),
            )
          else
            ...abogadosFiltrados.map((abg) {
              final categoria = abg['categorias_asesoria']?['nombre_mostrar'] ?? '';
              final especialidades = (abg['abogado_ramas'] as List? ?? [])
                  .map((item) => item['ramas_derecho']?['nombre']?.toString() ?? '')
                  .where((n) => n.isNotEmpty)
                  .toList();

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: const Color(0xFF1B365D),
                            foregroundColor: Colors.white,
                            child: Text(abg['nombre_completo'].toString().substring(0, 1).toUpperCase()),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(abg['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Text(categoria, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.green.shade300),
                            ),
                            child: Text(
                              '\$${abg['tarifa_personalizada']} / 1h',
                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green.shade800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: especialidades.map((esp) {
                          return Chip(
                            label: Text(esp, style: const TextStyle(fontSize: 11)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.blue.shade50,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.star, size: 16, color: Colors.amber.shade700),
                          Text(' ${abg['valoracion']}   ·   '),
                          const Icon(Icons.work_outline, size: 16, color: Colors.grey),
                          Text(' ${abg['anos_experiencia']} años exp.   ·   '),
                          Text('📍 ${abg['pais_ejercicio']}'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(abg['especialidad_descripcion']),
                      if (_esClienteExistente) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.event_available),
                            label: const Text('Contratar Asesoría Directa'),
                            onPressed: () => _iniciarContratacionDirecta(abg),
                          ),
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
