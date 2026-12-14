import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../main.dart';

class AdminCategoriasTab extends StatefulWidget {
  const AdminCategoriasTab({super.key});

  @override
  State<AdminCategoriasTab> createState() => _AdminCategoriasTabState();
}

class _AdminCategoriasTabState extends State<AdminCategoriasTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _categorias = [];
  int _maxPreguntasGratis = 5;
  bool _pagoMovilActivo = true;
  bool _transferenciaActiva = true;
  bool _zelleActivo = true;

  @override
  void initState() {
    super.initState();
    _cargarCategorias();
  }

  Future<void> _cargarCategorias() async {
    setState(() => _cargando = true);
    try {
      final data = await supabase
          .from('categorias_asesoria')
          .select()
          .order('precio_minimo', ascending: true);

      final configs = await supabase.from('configuracion_app').select();
      final Map<String, String> mapaCfg = {};
      for (final c in (configs as List)) {
        mapaCfg[c['clave']] = c['valor'].toString();
      }

      setState(() {
        _categorias = List<Map<String, dynamic>>.from(data);
        _maxPreguntasGratis = int.tryParse(mapaCfg['max_preguntas_gratis'] ?? '5') ?? 5;
        _pagoMovilActivo = (mapaCfg['metodo_pago_movil_activo'] ?? 'true') == 'true';
        _transferenciaActiva = (mapaCfg['metodo_transferencia_activo'] ?? 'true') == 'true';
        _zelleActivo = (mapaCfg['metodo_zelle_activo'] ?? 'true') == 'true';
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar configuración: $e')),
        );
      }
    }
  }

  Future<void> _cambiarMetodoPago(String clave, bool nuevoValor) async {
    await supabase.from('configuracion_app').update({
      'valor': nuevoValor.toString(),
      'actualizado_en': DateTime.now().toIso8601String(),
    }).eq('clave', clave);
    _cargarCategorias();
  }

  void _editarLimitePreguntas() {
    final ctrl = TextEditingController(text: _maxPreguntasGratis.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Preguntas Gratuitas por Proceso'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Cantidad de preguntas gratis',
            helperText: 'Aplica a todos los procesos legales nuevos que se abran.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              final nuevoValor = int.tryParse(ctrl.text.trim());
              if (nuevoValor == null || nuevoValor < 1 || nuevoValor > 50) return;

              await supabase.from('configuracion_app').update({
                'valor': nuevoValor.toString(),
                'actualizado_en': DateTime.now().toIso8601String(),
              }).eq('clave', 'max_preguntas_gratis');

              if (mounted) {
                Navigator.pop(ctx);
                _cargarCategorias();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Límite actualizado a $nuevoValor preguntas gratuitas por caso.'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  void _abrirEditorCategoria(Map<String, dynamic> cat) {
    final nombreCtrl = TextEditingController(text: cat['nombre_mostrar']);
    final descCtrl = TextEditingController(text: cat['descripcion'] ?? '');
    final minCtrl = TextEditingController(text: cat['precio_minimo'].toString());
    final maxCtrl = TextEditingController(text: (cat['precio_maximo'] ?? '').toString());
    final fijaCtrl = TextEditingController(text: (cat['tarifa_fija'] ?? cat['precio_minimo']).toString());
    String tipoTarifa = cat['tipo_tarifa'] ?? 'fija';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Configurar ${cat['nivel'].toString().toUpperCase()}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nombreCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre visible al cliente'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Descripción de la categoría'),
                ),
                const SizedBox(height: 16),
                const Text('Modalidad de Cobro:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'fija', label: Text('Tarifa Fija'), icon: Icon(Icons.lock)),
                    ButtonSegment(value: 'rango', label: Text('Por Rango'), icon: Icon(Icons.tune)),
                  ],
                  selected: {tipoTarifa},
                  onSelectionChanged: (val) => setModalState(() => tipoTarifa = val.first),
                ),
                const SizedBox(height: 16),
                if (tipoTarifa == 'fija') ...[
                  TextField(
                    controller: fijaCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Tarifa Fija Única (\$ USD)',
                      prefixText: '\$ ',
                    ),
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Mínimo (\$)', prefixText: '\$ '),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Máximo (\$)', prefixText: '\$ '),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                try {
                  final double? fija = double.tryParse(fijaCtrl.text.trim());
                  final double min = double.tryParse(minCtrl.text.trim()) ?? 20.0;
                  final double? max = double.tryParse(maxCtrl.text.trim());

                  await supabase.from('categorias_asesoria').update({
                    'nombre_mostrar': nombreCtrl.text.trim(),
                    'descripcion': descCtrl.text.trim(),
                    'tipo_tarifa': tipoTarifa,
                    'tarifa_fija': tipoTarifa == 'fija' ? fija : null,
                    'precio_minimo': tipoTarifa == 'fija' ? (fija ?? min) : min,
                    'precio_maximo': tipoTarifa == 'fija' ? (fija ?? min) : max,
                    'actualizado_en': DateTime.now().toIso8601String(),
                  }).eq('id', cat['id']);

                  if (tipoTarifa == 'fija' && fija != null) {
                    await supabase
                        .from('abogados')
                        .update({'tarifa_personalizada': fija})
                        .eq('categoria_id', cat['id']);
                  }

                  if (mounted) {
                    Navigator.pop(ctx);
                    _cargarCategorias();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Categoría actualizada correctamente'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.red),
                  );
                }
              },
              child: const Text('Guardar'),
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
      onRefresh: _cargarCategorias,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.indigo.shade50,
            margin: const EdgeInsets.only(bottom: 16),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF1B365D),
                foregroundColor: Colors.white,
                child: Icon(Icons.quiz),
              ),
              title: const Text('Consultas Gratuitas con IA por Caso', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Límite actual: $_maxPreguntasGratis preguntas gratis por cada proceso legal nuevo'),
              trailing: IconButton(
                icon: const Icon(Icons.edit),
                tooltip: 'Cambiar cantidad',
                onPressed: _editarLimitePreguntas,
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Métodos de Pago Habilitados al Cliente', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Pago Móvil'),
                    value: _pagoMovilActivo,
                    onChanged: (v) => _cambiarMetodoPago('metodo_pago_movil_activo', v),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Transferencia Nacional'),
                    value: _transferenciaActiva,
                    onChanged: (v) => _cambiarMetodoPago('metodo_transferencia_activo', v),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Zelle'),
                    value: _zelleActivo,
                    onChanged: (v) => _cambiarMetodoPago('metodo_zelle_activo', v),
                  ),
                ],
              ),
            ),
          ),
          const Text('Categorías y Tarifas de Asesoría', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          ..._categorias.map((cat) {
            final esFija = cat['tipo_tarifa'] == 'fija';
            final textoTarifa = esFija
                ? 'Tarifa Fija: \$${cat['tarifa_fija']} USD'
                : 'Rango: \$${cat['precio_minimo']} - \$${cat['precio_maximo']} USD';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: CircleAvatar(
                  backgroundColor: AppColors.primario,
                  foregroundColor: Colors.white,
                  child: Icon(esFija ? Icons.lock : Icons.tune),
                ),
                title: Text(cat['nombre_mostrar'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(cat['descripcion'] ?? ''),
                    const SizedBox(height: 8),
                    Chip(
                      label: Text(textoTarifa, style: const TextStyle(fontWeight: FontWeight.bold)),
                      backgroundColor: esFija ? Colors.blue.shade50 : Colors.amber.shade50,
                    ),
                  ],
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit),
                  tooltip: 'Editar tarifas',
                  onPressed: () => _abrirEditorCategoria(cat),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
