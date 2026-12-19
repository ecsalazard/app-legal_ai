import 'package:flutter/material.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';
import 'contratar_asesoria_screen.dart';
import '../../config/app_theme.dart';

class ClientAbogadosTab extends StatefulWidget {
  const ClientAbogadosTab({super.key});

  @override
  State<ClientAbogadosTab> createState() => _ClientAbogadosTabState();
}

class _ClientAbogadosTabState extends State<ClientAbogadosTab> {
  bool _cargando = true;
  bool _esClienteExistente = false;
  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _ramas = [];
  String _ramaFiltroId = 'todas';
  String _estadoFiltro = 'todos';

  @override
  void initState() {
    super.initState();
    _cargarDirectorio();
  }

  Future<void> _cargarDirectorio() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;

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

      final resCasos = await supabase
          .from('casos_legales')
          .select('id, preguntas_realizadas')
          .eq('cliente_id', userId);
      final listaCasos = List<Map<String, dynamic>>.from(resCasos);
      final yaUsoApp = listaCasos.length > 1 || listaCasos.any((c) => (c['preguntas_realizadas'] as int) > 0);

      setState(() {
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
      final nuevoCaso = await supabase
          .from('casos_legales')
          .insert({
            'cliente_id': userId,
            'titulo': 'Asesoría Directa con ${abogado['nombre_completo']}',
            'categoria_seleccionada_id': abogado['categoria_id'],
            'estado': 'limite_alcanzado',
          })
          .select('id')
          .single();

      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ContratarAsesoriaScreen(
              casoId: nuevoCaso['id'],
              abogadoPreseleccionado: abogado,
            ),
          ),
        ).then((_) => _cargarDirectorio());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final abogadosFiltrados = _abogados.where((a) {
      if (_ramaFiltroId != 'todas') {
        final ramasAbg = (a['abogado_ramas'] as List? ?? []);
        if (!ramasAbg.any((r) => r['rama_id'] == _ramaFiltroId)) return false;
      }
      if (_estadoFiltro != 'todos') {
        final estAbg = (a['estado_venezuela'] ?? 'Distrito Capital').toString();
        if (estAbg != _estadoFiltro) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _cargarDirectorio,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
          const SizedBox(height: 10),
          SelectorTeclado<String>(
            label: 'Filtrar por Estado de Residencia',
            icon: Icons.location_on_outlined,
            value: _estadoFiltro,
            items: [
              const DropdownMenuItem(value: 'todos', child: Text('Todos los estados de Venezuela')),
              ...FormValidators.estadosVenezuela.map((est) => DropdownMenuItem<String>(value: est, child: Text(est))),
            ],
            onChanged: (val) => setState(() => _estadoFiltro = val ?? 'todos'),
          ),
          const SizedBox(height: 14),
          if (abogadosFiltrados.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: Center(child: Text('No hay abogados activos con los filtros seleccionados.')),
            )
          else
            ...abogadosFiltrados.map((abg) {
              final categoria = abg['categorias_asesoria']?['nombre_mostrar'] ?? '';
              final estadoRes = abg['estado_venezuela'] ?? 'Distrito Capital';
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
                            backgroundColor: AppColors.primario,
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
                              'USD ${abg['tarifa_personalizada']} / 1h',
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
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.star, size: 16, color: Colors.amber.shade700),
                              Text(' ${abg['valoracion']}'),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.work_outline, size: 16, color: Colors.grey),
                              Text(' ${abg['anos_experiencia']} años exp.'),
                            ],
                          ),
                          Text('📍 $estadoRes, ${abg['pais_ejercicio']}'),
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