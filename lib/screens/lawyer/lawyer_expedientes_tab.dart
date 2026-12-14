import 'package:flutter/material.dart';
import '../../main.dart';
import '../shared/documentos_cliente_widget.dart';

class LawyerExpedientesTab extends StatefulWidget {
  final String abogadoId;
  const LawyerExpedientesTab({super.key, required this.abogadoId});

  @override
  State<LawyerExpedientesTab> createState() => _LawyerExpedientesTabState();
}

class _LawyerExpedientesTabState extends State<LawyerExpedientesTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _expedientesClientes = [];
  String _busqueda = '';

  @override
  void initState() {
    super.initState();
    _cargarExpedientes();
  }

  Future<void> _cargarExpedientes() async {
    setState(() => _cargando = true);
    try {
      final res = await supabase
          .from('citas')
          .select('*, perfiles!citas_cliente_id_fkey(id, nombre_completo, email, telefono), casos_legales(id, titulo, estado, notas_abogado, creado_en, ramas_derecho(nombre))')
          .eq('abogado_id', widget.abogadoId)
          .order('fecha', ascending: false);

      final listaCitas = List<Map<String, dynamic>>.from(res);

      final Map<String, Map<String, dynamic>> agrupados = {};
      for (final cita in listaCitas) {
        final perfil = cita['perfiles'];
        if (perfil == null) continue;
        final cId = perfil['id'].toString();

        agrupados.putIfAbsent(cId, () => {
              'cliente': perfil,
              'casos': <Map<String, dynamic>>[],
            });

        agrupados[cId]!['casos'].add({
          'cita_fecha': cita['fecha'],
          'cita_estado': cita['estado'],
          'resumen_ia': cita['resumen_preguntas_ia'] ?? [],
          'caso': cita['casos_legales'] ?? {},
        });
      }

      setState(() {
        _expedientesClientes = agrupados.values.toList();
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar expedientes: $e')));
      }
    }
  }

  void _editarNotasCaso(Map<String, dynamic> caso) {
    final notasCtrl = TextEditingController(text: caso['notas_abogado'] ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Notas del Expediente · ${caso['titulo']}'),
        content: SizedBox(
          width: 480,
          child: TextField(
            controller: notasCtrl,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Anotaciones jurídicas privadas del abogado',
              hintText: 'Registra aquí estrategia legal, plazos procesales, recaudos pendientes...',
              alignLabelWithHint: true,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              await supabase
                  .from('casos_legales')
                  .update({'notas_abogado': notasCtrl.text.trim()})
                  .eq('id', caso['id']);

              if (mounted) {
                Navigator.pop(ctx);
                _cargarExpedientes();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Notas del caso guardadas'), backgroundColor: Colors.green),
                );
              }
            },
            child: const Text('Guardar Notas'),
          ),
        ],
      ),
    );
  }

  void _verHistorialIA(List<dynamic> historial, String titulo) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Consultas IA · $titulo'),
        content: SizedBox(
          width: 520,
          height: 380,
          child: historial.isEmpty
              ? const Center(child: Text('Contratación directa sin preguntas previas a la IA.'))
              : ListView.builder(
                  itemCount: historial.length,
                  itemBuilder: (context, idx) {
                    final m = historial[idx];
                    final esUsr = m['emisor'] == 'usuario';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: esUsr ? Colors.blue.shade50 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${esUsr ? "👤 Cliente" : "⚖️ IA"}: ${m['contenido']}'),
                    );
                  },
                ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))],
      ),
    );
  }

  void _abrirDetalleExpediente(Map<String, dynamic> exp) {
    final cliente = exp['cliente'];
    final casos = List<Map<String, dynamic>>.from(exp['casos']);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.88,
          child: Column(
            children: [
              // Cabecera fija del cliente
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Expediente: ${cliente['nombre_completo']}',
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text('📧 ${cliente['email']}  |  📱 ${cliente['telefono'] ?? 'N/A'}', style: const TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
              ),
              // Pestañas separadas para que los documentos nunca empujen los casos
              TabBar(
                tabs: [
                  Tab(
                    icon: const Icon(Icons.history_edu, size: 18),
                    text: 'Histórico de Casos (${casos.length})',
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
                    // PESTAÑA 1: HISTÓRICO DE CASOS
                    ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: casos.length,
                      itemBuilder: (context, idx) {
                        final item = casos[idx];
                        final caso = item['caso'] ?? {};
                        final rama = caso['ramas_derecho']?['nombre'] ?? 'General';
                        final notas = caso['notas_abogado']?.toString() ?? '';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        caso['titulo'] ?? 'Caso Legal',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      ),
                                    ),
                                    Chip(label: Text(rama, style: const TextStyle(fontSize: 11))),
                                  ],
                                ),
                                Text('Cita: ${item['cita_fecha']} · Estado: ${item['cita_estado'].toString().toUpperCase()}'),
                                if (notas.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(8)),
                                    child: Text('📝 Notas: $notas', style: const TextStyle(fontSize: 13)),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.history_edu, size: 16),
                                      label: const Text('Ver Consultas IA'),
                                      onPressed: () => _verHistorialIA(item['resumen_ia'], caso['titulo'] ?? ''),
                                    ),
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.edit_note, size: 16),
                                      label: const Text('Notas del Caso'),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _editarNotasCaso(caso);
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    // PESTAÑA 2: REPOSITORIO DE DOCUMENTOS PDF DEL CLIENTE
                    SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: DocumentosClienteWidget(
                        clienteId: cliente['id'],
                        rolActual: 'abogado',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final filtrados = _busqueda.isEmpty
        ? _expedientesClientes
        : _expedientesClientes.where((e) {
            final nombre = (e['cliente']?['nombre_completo'] ?? '').toString().toLowerCase();
            final email = (e['cliente']?['email'] ?? '').toString().toLowerCase();
            return nombre.contains(_busqueda.toLowerCase()) || email.contains(_busqueda.toLowerCase());
          }).toList();

    return RefreshIndicator(
      onRefresh: _cargarExpedientes,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: const InputDecoration(
              labelText: 'Buscar expediente por nombre o correo del cliente',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _busqueda = v),
          ),
          const SizedBox(height: 14),
          if (filtrados.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aún no tienes expedientes de clientes registrados.')),
            )
          else
            ...filtrados.map((exp) {
              final cliente = exp['cliente'];
              final totalCasos = (exp['casos'] as List).length;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF6B1D2F),
                    foregroundColor: Colors.white,
                    child: Text(cliente['nombre_completo'].toString().substring(0, 1).toUpperCase()),
                  ),
                  title: Text(cliente['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${cliente['email']} · $totalCasos ${totalCasos == 1 ? "caso" : "casos"} en historial'),
                  trailing: const Icon(Icons.folder_open),
                  onTap: () => _abrirDetalleExpediente(exp),
                ),
              );
            }),
        ],
      ),
    );
  }
}
