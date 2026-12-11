import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class AdminAbogadosTab extends StatefulWidget {
  const AdminAbogadosTab({super.key});

  @override
  State<AdminAbogadosTab> createState() => _AdminAbogadosTabState();
}

class _AdminAbogadosTabState extends State<AdminAbogadosTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _ramas = [];
  List<Map<String, dynamic>> _categorias = [];

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final resAbogados = await supabase
          .from('abogados')
          .select('*, abogado_ramas(rama_id, ramas_derecho(id, nombre)), categorias_asesoria(nombre_mostrar, tipo_tarifa, tarifa_fija, precio_minimo, precio_maximo)')
          .order('creado_en', ascending: false);

      final resRamas = await supabase.from('ramas_derecho').select().eq('activa', true).order('nombre');
      final resCats = await supabase.from('categorias_asesoria').select().eq('activa', true).order('precio_minimo');

      setState(() {
        _abogados = List<Map<String, dynamic>>.from(resAbogados);
        _ramas = List<Map<String, dynamic>>.from(resRamas);
        _categorias = List<Map<String, dynamic>>.from(resCats);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _abrirFormularioAbogado([Map<String, dynamic>? abogadoExistente]) {
    final formKey = GlobalKey<FormState>();
    final esEdicion = abogadoExistente != null;
    final nombreCtrl = TextEditingController(text: abogadoExistente?['nombre_completo'] ?? '');
    final emailCtrl = TextEditingController(text: abogadoExistente?['email'] ?? '');
    final telCtrl = TextEditingController(text: abogadoExistente?['telefono'] ?? '');
    final inpreCtrl = TextEditingController(text: abogadoExistente?['numero_inpre'] ?? '');
    final expCtrl = TextEditingController(text: (abogadoExistente?['anos_experiencia'] ?? 3).toString());
    final valCtrl = TextEditingController(text: (abogadoExistente?['valoracion'] ?? 5.0).toString());
    final descCtrl = TextEditingController(text: abogadoExistente?['especialidad_descripcion'] ?? '');
    final tarifaCtrl = TextEditingController(
      text: (abogadoExistente?['tarifa_personalizada'] ?? '').toString(),
    );

    // Extraer ramas ya asignadas al abogado
    final Set<String> ramasSeleccionadas = {};
    if (abogadoExistente != null && abogadoExistente['abogado_ramas'] != null) {
      for (final item in (abogadoExistente['abogado_ramas'] as List)) {
        if (item['rama_id'] != null) ramasSeleccionadas.add(item['rama_id']);
      }
    } else if (_ramas.isNotEmpty) {
      ramasSeleccionadas.add(_ramas.first['id']);
    }

    String? categoriaId = abogadoExistente?['categoria_id'] ?? (_categorias.isNotEmpty ? _categorias.first['id'] : null);
    String pais = abogadoExistente?['pais_ejercicio'] ?? 'Venezuela';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final catSeleccionada = _categorias.firstWhere(
            (c) => c['id'] == categoriaId,
            orElse: () => {},
          );
          final esFija = catSeleccionada['tipo_tarifa'] == 'fija';

          return AlertDialog(
            title: Text(esEdicion ? 'Editar Abogado' : 'Registrar Nuevo Abogado'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: nombreCtrl,
                        decoration: const InputDecoration(labelText: 'Nombre Completo *', prefixIcon: Icon(Icons.person)),
                        validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa el nombre completo' : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(labelText: 'Correo Electrónico *', prefixIcon: Icon(Icons.email)),
                              validator: FormValidators.validarEmail,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: telCtrl,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                              decoration: const InputDecoration(labelText: 'Teléfono Móvil *', prefixIcon: Icon(Icons.phone)),
                              validator: FormValidators.validarTelefono,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: inpreCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'N° Inpreabogado *',
                                hintText: 'Ej: 124589',
                                prefixIcon: Icon(Icons.badge),
                              ),
                              validator: (v) => v == null || v.trim().length < 4 ? 'Mínimo 4 dígitos' : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SelectorTeclado<String>(
                              label: 'País',
                              value: pais,
                              items: const [
                                DropdownMenuItem(value: 'Venezuela', child: Text('Venezuela')),
                                DropdownMenuItem(value: 'Chile', child: Text('Chile')),
                                DropdownMenuItem(value: 'España', child: Text('España')),
                              ],
                              onChanged: (v) => setModalState(() => pais = v!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Selección múltiple de Especializaciones
                      const Text('Especializaciones / Ramas del Derecho *:', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _ramas.map((r) {
                          final id = r['id'] as String;
                          final seleccionada = ramasSeleccionadas.contains(id);
                          return FilterChip(
                            label: Text(r['nombre']),
                            selected: seleccionada,
                            onSelected: (sel) {
                              setModalState(() {
                                sel ? ramasSeleccionadas.add(id) : ramasSeleccionadas.remove(id);
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),

                      SelectorTeclado<String>(
                        label: 'Categoría / Nivel',
                        value: categoriaId,
                        items: _categorias.map((c) {
                          return DropdownMenuItem<String>(value: c['id'], child: Text(c['nombre_mostrar']));
                        }).toList(),
                        onChanged: (v) => setModalState(() => categoriaId = v),
                      ),
                      const SizedBox(height: 12),

                      if (catSeleccionada.isNotEmpty)
                        if (esFija)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Tarifa Fija de categoría: \$${catSeleccionada['tarifa_fija']} USD',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B365D)),
                            ),
                          )
                        else
                          TextFormField(
                            controller: tarifaCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              labelText: 'Tarifa Individual (\$ USD) *',
                              helperText: 'Rango permitido: \$${catSeleccionada['precio_minimo']} - \$${catSeleccionada['precio_maximo']}',
                              prefixText: '\$ ',
                            ),
                            validator: (v) => double.tryParse(v ?? '') == null ? 'Ingresa un monto válido' : null,
                          ),

                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: expCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(labelText: 'Años Experiencia'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: valCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'Valoración (1.0 - 5.0)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Descripción breve de su especialidad *'),
                        validator: (v) => v == null || v.trim().isEmpty ? 'Ingresa una descripción' : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  if (ramasSeleccionadas.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Selecciona al menos una especialización para el abogado.'), backgroundColor: Colors.orange),
                    );
                    return;
                  }

                  try {
                    final datos = {
                      'nombre_completo': nombreCtrl.text.trim(),
                      'email': emailCtrl.text.trim().toLowerCase(),
                      'telefono': telCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), ''),
                      'numero_inpre': inpreCtrl.text.trim(),
                      'pais_ejercicio': pais,
                      'rama_id': ramasSeleccionadas.first, // Rama principal de respaldo
                      'categoria_id': categoriaId,
                      'tarifa_personalizada': esFija
                          ? catSeleccionada['tarifa_fija']
                          : double.tryParse(tarifaCtrl.text.trim()),
                      'anos_experiencia': int.tryParse(expCtrl.text.trim()) ?? 1,
                      'valoracion': double.tryParse(valCtrl.text.trim()) ?? 5.0,
                      'especialidad_descripcion': descCtrl.text.trim(),
                    };

                    String abogadoId;
                    if (esEdicion) {
                      abogadoId = abogadoExistente['id'];
                      await supabase.from('abogados').update(datos).eq('id', abogadoId);
                      await supabase.from('abogado_ramas').delete().eq('abogado_id', abogadoId);
                    } else {
                      final inserted = await supabase.from('abogados').insert(datos).select('id').single();
                      abogadoId = inserted['id'];
                    }

                    // Insertar todas las especializaciones seleccionadas
                    final filasRamas = ramasSeleccionadas.map((rId) => {
                      'abogado_id': abogadoId,
                      'rama_id': rId,
                    }).toList();
                    await supabase.from('abogado_ramas').insert(filasRamas);

                    if (mounted) {
                      Navigator.pop(ctx);
                      _cargarTodo();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(esEdicion ? 'Abogado actualizado' : 'Abogado registrado con éxito'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    }
                  } catch (e) {
                    String mensajeError = 'Error al guardar: $e';
                    if (e.toString().contains('abogados_numero_inpre_unique')) {
                      mensajeError = 'Ya existe un abogado registrado con ese N° de Inpreabogado.';
                    } else if (e.toString().contains('abogados_email_unique')) {
                      mensajeError = 'Ya existe un abogado registrado con ese correo electrónico.';
                    } else if (e.toString().contains('abogados_telefono_unique')) {
                      mensajeError = 'Ya existe un abogado registrado con ese número de teléfono.';
                    }
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(mensajeError), backgroundColor: Colors.red),
                      );
                    }
                  }
                },
                child: const Text('Guardar Abogado'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _cambiarEstadoActivo(String id, bool nuevoEstado) async {
    await supabase.from('abogados').update({'activo': nuevoEstado}).eq('id', id);
    _cargarTodo();
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormularioAbogado(),
        icon: const Icon(Icons.person_add),
        label: const Text('Nuevo Abogado'),
      ),
      body: _abogados.isEmpty
          ? const Center(child: Text('Aún no hay abogados cargados.\nPulsa "+ Nuevo Abogado" para empezar.', textAlign: TextAlign.center))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: _abogados.length,
              itemBuilder: (context, index) {
                final abg = _abogados[index];
                final activo = abg['activo'] as bool;
                final cat = abg['categorias_asesoria']?['nombre_mostrar'] ?? 'Sin categoría';
                final listaRamas = (abg['abogado_ramas'] as List? ?? [])
                    .map((item) => item['ramas_derecho']?['nombre']?.toString() ?? '')
                    .where((n) => n.isNotEmpty)
                    .toList();

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${abg['nombre_completo']} (Inpre: ${abg['numero_inpre'] ?? 'N/A'})',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                            Switch(
                              value: activo,
                              onChanged: (val) => _cambiarEstadoActivo(abg['id'], val),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _abrirFormularioAbogado(abg),
                            ),
                          ],
                        ),
                        Text(cat, style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: listaRamas.map((nombreRama) {
                            return Chip(
                              label: Text(nombreRama, style: const TextStyle(fontSize: 11)),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: Colors.blue.shade50,
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '📧 ${abg['email'] ?? 'Sin correo'}   |   📱 ${abg['telefono'] ?? 'Sin teléfono'}',
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(Icons.star, size: 16, color: Colors.amber.shade700),
                            Text(' ${abg['valoracion']}  ·  '),
                            Text('${abg['anos_experiencia']} años exp.  ·  '),
                            Text(
                              '\$${abg['tarifa_personalizada']} USD/h',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(abg['especialidad_descripcion'], maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
