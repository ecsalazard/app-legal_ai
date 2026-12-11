import 'package:flutter/material.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class AdminBaseLegalTab extends StatefulWidget {
  const AdminBaseLegalTab({super.key});

  @override
  State<AdminBaseLegalTab> createState() => _AdminBaseLegalTabState();
}

class _AdminBaseLegalTabState extends State<AdminBaseLegalTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _documentos = [];
  List<Map<String, dynamic>> _ramas = [];

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final resDocs = await supabase
          .from('base_legal_documentos')
          .select('id, titulo_ley, articulo_o_seccion, contenido, creado_en, ramas_derecho(nombre)')
          .order('creado_en', ascending: false);

      final resRamas = await supabase.from('ramas_derecho').select().eq('activa', true).order('nombre');

      setState(() {
        _documentos = List<Map<String, dynamic>>.from(resDocs);
        _ramas = List<Map<String, dynamic>>.from(resRamas);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _abrirFormularioLey() {
    final formKey = GlobalKey<FormState>();
    final tituloCtrl = TextEditingController();
    final articuloCtrl = TextEditingController();
    final contenidoCtrl = TextEditingController();
    final fuenteCtrl = TextEditingController();
    String? ramaId = _ramas.isNotEmpty ? _ramas.first['id'] : null;
    bool guardando = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Alimentar Base Legal de la IA'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SelectorTeclado<String>(
                      label: 'Rama del Derecho Venezolano',
                      value: ramaId,
                      items: _ramas.map((r) => DropdownMenuItem<String>(value: r['id'], child: Text(r['nombre']))).toList(),
                      onChanged: (v) => setModalState(() => ramaId = v),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: tituloCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la Ley o Código *',
                        hintText: 'Ej: Ley Orgánica del Trabajo (LOTTT)',
                      ),
                      validator: (v) => v == null || v.trim().isEmpty ? 'Requerido' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: articuloCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Artículo o Sección',
                        hintText: 'Ej: Artículo 142 - Prestaciones Sociales',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: contenidoCtrl,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'Texto legal o jurisprudencia *',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => v == null || v.trim().length < 20 ? 'Ingresa el contenido legal completo' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: fuenteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Enlace oficial Gaceta / TSJ (Opcional)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: guardando ? null : () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton.icon(
              icon: guardando
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.auto_awesome),
              label: Text(guardando ? 'Indexando IA...' : 'Guardar e Indexar en IA'),
              onPressed: guardando
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setModalState(() => guardando = true);
                      try {
                        final res = await supabase.functions.invoke(
                          'legal-ai-chat',
                          body: {
                            'accion': 'indexar_ley',
                            'titulo_ley': tituloCtrl.text.trim(),
                            'articulo_o_seccion': articuloCtrl.text.trim(),
                            'contenido': contenidoCtrl.text.trim(),
                            'rama_id': ramaId,
                            'fuente_url': fuenteCtrl.text.trim(),
                            'subido_por': supabase.auth.currentUser?.id,
                          },
                        );

                        if (res.status != 200) {
                          throw Exception(res.data?['error'] ?? 'Error al indexar');
                        }

                        if (mounted) {
                          Navigator.pop(ctx);
                          _cargarTodo();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Documento indexado en la memoria vectorial de la IA.'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } catch (e) {
                        setModalState(() => guardando = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _eliminarDocumento(String id) async {
    await supabase.from('base_legal_documentos').delete().eq('id', id);
    _cargarTodo();
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirFormularioLey,
        icon: const Icon(Icons.post_add),
        label: const Text('Cargar Ley / Artículo'),
      ),
      body: _documentos.isEmpty
          ? const Center(
              child: Text(
                'Aún no has cargado artículos en la base legal interna.\nPulsa "+ Cargar Ley / Artículo" para alimentar a la IA.',
                textAlign: TextAlign.center,
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: _documentos.length,
              itemBuilder: (context, index) {
                final doc = _documentos[index];
                final rama = doc['ramas_derecho']?['nombre'] ?? 'General';

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF1B365D),
                      foregroundColor: Colors.white,
                      child: Icon(Icons.menu_book),
                    ),
                    title: Text(
                      '${doc['titulo_ley']} ${doc['articulo_o_seccion'] != null && doc['articulo_o_seccion'].toString().isNotEmpty ? "· ${doc['articulo_o_seccion']}" : ""}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rama: $rama', style: TextStyle(color: Colors.blue.shade800, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 4),
                        Text(doc['contenido'], maxLines: 3, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _eliminarDocumento(doc['id']),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
