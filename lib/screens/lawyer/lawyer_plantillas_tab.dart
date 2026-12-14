import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';

class LawyerPlantillasTab extends StatefulWidget {
  final Map<String, dynamic> perfilAbogado;
  const LawyerPlantillasTab({super.key, required this.perfilAbogado});

  @override
  State<LawyerPlantillasTab> createState() => _LawyerPlantillasTabState();
}

class _LawyerPlantillasTabState extends State<LawyerPlantillasTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _plantillas = [];
  List<Map<String, dynamic>> _clientesAbogado = [];

  @override
  void initState() {
    super.initState();
    _cargarPlantillasYClientes();
  }

  Future<void> _cargarPlantillasYClientes() async {
    setState(() => _cargando = true);
    try {
      final resPlantillas = await supabase
          .from('plantillas_legales')
          .select('*, ramas_derecho(nombre)')
          .order('creado_en', ascending: false);

      final resCitas = await supabase
          .from('citas')
          .select('perfiles!citas_cliente_id_fkey(id, nombre_completo, email), casos_legales(titulo)')
          .eq('abogado_id', widget.perfilAbogado['id']);

      final Map<String, Map<String, dynamic>> unicos = {};
      for (final c in (resCitas as List)) {
        final p = c['perfiles'];
        if (p != null) {
          unicos[p['id']] = {
            'id': p['id'],
            'nombre': p['nombre_completo'],
            'caso': c['casos_legales']?['titulo'] ?? 'Asunto Legal',
          };
        }
      }

      setState(() {
        _plantillas = List<Map<String, dynamic>>.from(resPlantillas);
        _clientesAbogado = unicos.values.toList();
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  String _rellenarEtiquetas(String textoBase, Map<String, dynamic>? clienteSel) {
    final hoy = DateTime.now().toIso8601String().split('T').first;
    var res = textoBase
        .replaceAll('{{NOMBRE_ABOGADO}}', widget.perfilAbogado['nombre_completo'] ?? '')
        .replaceAll('{{INPRE_ABOGADO}}', widget.perfilAbogado['numero_inpre'] ?? 'N/A')
        .replaceAll('{{FECHA_ACTUAL}}', hoy);

    if (clienteSel != null) {
      res = res
          .replaceAll('{{NOMBRE_CLIENTE}}', clienteSel['nombre'] ?? '')
          .replaceAll('{{TITULO_CASO}}', clienteSel['caso'] ?? '');
    }
    return res;
  }

  void _abrirGeneradorDocumento(Map<String, dynamic> plantilla) {
    Map<String, dynamic>? clienteElegido = _clientesAbogado.isNotEmpty ? _clientesAbogado.first : null;
    final editorCtrl = TextEditingController(
      text: _rellenarEtiquetas(plantilla['contenido_plantilla'], clienteElegido),
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(plantilla['titulo']),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_clientesAbogado.isNotEmpty) ...[
                    const Text('Autorrellenar con datos de un cliente de tu expediente:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<Map<String, dynamic>>(
                      value: clienteElegido,
                      items: _clientesAbogado
                          .map((c) => DropdownMenuItem(value: c, child: Text('${c['nombre']} (${c['caso']})')))
                          .toList(),
                      onChanged: (val) {
                        setModalState(() {
                          clienteElegido = val;
                          editorCtrl.text = _rellenarEtiquetas(plantilla['contenido_plantilla'], val);
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: editorCtrl,
                    maxLines: 14,
                    decoration: const InputDecoration(
                      labelText: 'Vista previa editable del escrito legal',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            FilledButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copiar Documento Completo'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: editorCtrl.text));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Escrito copiado al portapapeles listo para pegar en Word/Docs'), backgroundColor: Colors.green),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _crearPlantillaPropia() {
    final tituloCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final contenidoCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva Plantilla Personalizada'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: tituloCtrl, decoration: const InputDecoration(labelText: 'Título de la Plantilla *')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Descripción breve')),
                const SizedBox(height: 10),
                TextField(
                  controller: contenidoCtrl,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Contenido del escrito *',
                    helperText: 'Variables disponibles: {{NOMBRE_CLIENTE}}, {{NOMBRE_ABOGADO}}, {{INPRE_ABOGADO}}, {{TITULO_CASO}}, {{FECHA_ACTUAL}}',
                    helperMaxLines: 2,
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (tituloCtrl.text.trim().isEmpty || contenidoCtrl.text.trim().isEmpty) return;
              await supabase.from('plantillas_legales').insert({
                'creado_por': supabase.auth.currentUser!.id,
                'es_global': false,
                'titulo': tituloCtrl.text.trim(),
                'descripcion': descCtrl.text.trim(),
                'contenido_plantilla': contenidoCtrl.text.trim(),
              });
              if (mounted) {
                Navigator.pop(ctx);
                _cargarPlantillasYClientes();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Plantilla guardada en tu biblioteca'), backgroundColor: Colors.green),
                );
              }
            },
            child: const Text('Guardar Plantilla'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _cargarPlantillasYClientes,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Biblioteca de Plantillas Legales', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              FilledButton.icon(
                onPressed: _crearPlantillaPropia,
                icon: const Icon(Icons.add),
                label: const Text('Nueva Plantilla'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._plantillas.map((p) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.description)),
                  title: Text(p['titulo'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(p['descripcion'] ?? 'Modelo jurídico editable'),
                  trailing: const Icon(Icons.auto_fix_high),
                  onTap: () => _abrirGeneradorDocumento(p),
                ),
              )),
        ],
      ),
    );
  }
}
